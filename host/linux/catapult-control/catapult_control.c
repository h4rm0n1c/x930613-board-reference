// SPDX-License-Identifier: GPL-2.0-only
#include <linux/device.h>
#include <linux/atomic.h>
#include <linux/interrupt.h>
#include <linux/io.h>
#include <linux/limits.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/pci.h>
#include <linux/slab.h>
#include <linux/sysfs.h>
#include <linux/workqueue.h>

#include "catapult_control_fault.h"

#define CATP_VENDOR_ID       0x1172
#define CATP_DEVICE_ID       0x0001
#define CATP_CLASS_CODE      0xff0000
#define CATP_BAR             0
#define CATP_BAR_MIN_SIZE    4096
#define CATP_BAR_MAX_SIZE    16384
#define CATP_HIP_BAR         2
#define CATP_HIP_BAR_SIZE    0x8000
#define CATP_HIP_IRQ_STATUS  0x40
#define CATP_HIP_IRQ_ENABLE  0x50
#define CATP_HIP_EVENT_IRQ   BIT(1)
#define CATP_DMA_BASE        0x4000
#define CATP_DMA_STATUS      (CATP_DMA_BASE + 0x00)
#define CATP_DMA_READ_ADDR   (CATP_DMA_BASE + 0x04)
#define CATP_DMA_WRITE_ADDR  (CATP_DMA_BASE + 0x08)
#define CATP_DMA_LENGTH      (CATP_DMA_BASE + 0x0c)
#define CATP_DMA_CONTROL     (CATP_DMA_BASE + 0x18)
#define CATP_DMA_RESET_VALUE 0x84
#define CATP_MAGIC           0x000
#define CATP_ABI_VERSION     0x004
#define CATP_HEADER_LENGTH   0x008
#define CATP_WINDOW_LENGTH   0x00c
#define CATP_DIRECTORY_OFF   0x010
#define CATP_DIRECTORY_COUNT 0x014
#define CATP_DIRECTORY_STRIDE 0x018
#define CATP_EVENT_OFFSET   0x024
#define CATP_EVENT_LENGTH   0x028
#define CATP_GLOBAL_STATUS   0x300
#define CATP_BAD_PAGES       0x308
#define CATP_EVENT_COUNT     0x30c
#define CATP_EVENT_DROPPED   0x310
#define CATP_EVENT_ACK       0x314
#define CATP_EVENT_REJECTED  0x318
#define CATP_EVENT_SEQUENCE  0x31c
#define CATP_EVENT_TEST      0x320
#define CATP_EVENT_TEST_ACCEPTED 0x324
#define CATP_EVENT_HEAD      0x400
#define CATP_EVENT_CAPACITY  8
#define CATP_EVENT_POLL_MS   250
#define CATP_MAGIC_VALUE     0x50544143
#define CATP_ABI_0_3         0x00000003
#define CATP_ABI_0_4         0x00000004
#define CATP_ABI_0_5         0x00000005
#define CATP_ABI_0_6         0x00000006
#define CATP_ABI_0_11        0x0000000b
#define CATP_EVENT_TEST_MAGIC 0x54534554

static bool polling_only;
module_param(polling_only, bool, 0444);
MODULE_PARM_DESC(polling_only,
		 "Use event polling without allocating MSI vectors");

struct catp_event {
	u32 sequence;
	u32 timestamp;
	u32 metadata;
	u32 payload;
};

struct catp_device {
	struct device *dev;
	struct pci_dev *pdev;
	void __iomem *bar0;
	resource_size_t bar0_size;
	void __iomem *hip_bar;
	u32 abi_version;
	u32 mmio_fault_offset;
	bool mmio_fault_hip;
	struct mutex mmio_lock;
	struct mutex event_lock;
	atomic_t mmio_failed;
	atomic_t recovering;
	atomic_t mmio_fault_handled;
	atomic_t bus_master_enabled;
	struct delayed_work event_poll_work;
	struct catp_event event_history[CATP_EVENT_CAPACITY];
	u32 event_history_head;
	u32 event_history_count;
	u32 event_history_dropped;
	atomic_t event_irq_count[2];
	int irq[2];
	struct catp_irq_context *irq_context;
	bool irq_vectors_allocated;
	bool irq_requested[2];
	u32 saved_hip_irq_enable;
	bool hip_irq_enable_saved;
	bool irq_active;
	bool removing;
	bool restore_memory_decode;
};

struct catp_irq_context {
	struct catp_device *catp;
	unsigned int vector;
};

static int catp_validate_abi_recovery(struct catp_device *catp);
static int catp_validate_dma_idle_recovery(struct catp_device *catp);

static void catp_record_mmio_failure(struct catp_device *catp, bool hip,
				     u32 offset)
{
	WRITE_ONCE(catp->mmio_fault_hip, hip);
	WRITE_ONCE(catp->mmio_fault_offset, offset);
	atomic_set(&catp->mmio_failed, 1);
}

static void catp_restore_command(struct pci_dev *pdev, bool memory_decode)
{
	u16 command;

	if (pci_read_config_word(pdev, PCI_COMMAND, &command) != PCIBIOS_SUCCESSFUL)
		return;
	command &= ~(PCI_COMMAND_MASTER | PCI_COMMAND_MEMORY);
	if (memory_decode)
		command |= PCI_COMMAND_MEMORY;
	pci_write_config_word(pdev, PCI_COMMAND, command);
}

/* A failed MMIO read is terminal for this bind. Stop MSI and BME through PCI
 * configuration space, and never let the watchdog repeat an unsafe BAR read.
 */
static void catp_latch_mmio_failure(struct catp_device *catp)
{
	unsigned int actions;
	int bus_master_enabled;
	int first_fault;

	atomic_set(&catp->mmio_failed, 1);
	first_fault = atomic_cmpxchg(&catp->mmio_fault_handled, 0, 1) == 0;
	if (!first_fault)
		return;

	bus_master_enabled = atomic_xchg(&catp->bus_master_enabled, 0);
	actions = catp_mmio_failure_actions(catp->irq_requested[0],
					     bus_master_enabled);
	if (actions & CATP_FAULT_STOP_EVENTS)
		WRITE_ONCE(catp->irq_active, false);
	if (actions & CATP_FAULT_DISABLE_IRQ)
		disable_irq_nosync(catp->irq[0]);
	if (actions & CATP_FAULT_CLEAR_BME)
		pci_clear_master(catp->pdev);
	dev_err_ratelimited(catp->dev,
			    "MMIO read failed on BAR%u+0x%04x; stopping access and disabling bus mastering\n",
			    READ_ONCE(catp->mmio_fault_hip) ? CATP_HIP_BAR : CATP_BAR,
			    READ_ONCE(catp->mmio_fault_offset));
}

static int catp_read_register(struct catp_device *catp, u32 offset, u32 *value)
{
	if (offset > catp->bar0_size - sizeof(*value) || (offset & 3))
		return -EINVAL;
	if (atomic_read(&catp->mmio_failed) || atomic_read(&catp->recovering))
		return -EIO;

	mutex_lock(&catp->mmio_lock);
	if (atomic_read(&catp->mmio_failed) || atomic_read(&catp->recovering)) {
		mutex_unlock(&catp->mmio_lock);
		return -EIO;
	}
	*value = readl(catp->bar0 + offset);
	if (catp_mmio_read_failed(*value))
		catp_record_mmio_failure(catp, false, offset);
	mutex_unlock(&catp->mmio_lock);

	if (catp_mmio_read_failed(*value)) {
		catp_latch_mmio_failure(catp);
		return -EIO;
	}
	return 0;
}

/* Used only by slot_reset(), while recovering blocks userspace and workers. */
static int catp_read_register_recovery(struct catp_device *catp, u32 offset,
					       u32 *value)
{
	if (offset > catp->bar0_size - sizeof(*value) || (offset & 3))
		return -EINVAL;

	mutex_lock(&catp->mmio_lock);
	*value = readl(catp->bar0 + offset);
	mutex_unlock(&catp->mmio_lock);
	return catp_mmio_read_failed(*value) ? -EIO : 0;
}

static int catp_write_register(struct catp_device *catp, u32 offset, u32 value)
{
	if (offset > catp->bar0_size - sizeof(value) || (offset & 3))
		return -EINVAL;
	if (atomic_read(&catp->mmio_failed) || atomic_read(&catp->recovering))
		return -EIO;

	mutex_lock(&catp->mmio_lock);
	if (atomic_read(&catp->mmio_failed) || atomic_read(&catp->recovering)) {
		mutex_unlock(&catp->mmio_lock);
		return -EIO;
	}
	writel(value, catp->bar0 + offset);
	/* Flush the posted write before checking the sequence-checked pop. */
	if (catp_mmio_read_failed(readl(catp->bar0 + CATP_EVENT_COUNT)))
		catp_record_mmio_failure(catp, false, CATP_EVENT_COUNT);
	mutex_unlock(&catp->mmio_lock);
	if (atomic_read(&catp->mmio_failed)) {
		catp_latch_mmio_failure(catp);
		return -EIO;
	}
	return 0;
}

static int catp_read_hip_register_recovery(struct catp_device *catp, u32 offset,
						   u32 *value)
{
	if (offset > CATP_HIP_BAR_SIZE - sizeof(*value) || (offset & 3))
		return -EINVAL;

	mutex_lock(&catp->mmio_lock);
	*value = readl(catp->hip_bar + offset);
	mutex_unlock(&catp->mmio_lock);
	return catp_mmio_read_failed(*value) ? -EIO : 0;
}

static int catp_read_hip_register(struct catp_device *catp, u32 offset,
				  u32 *value)
{
	if (offset > CATP_HIP_BAR_SIZE - sizeof(*value) || (offset & 3))
		return -EINVAL;
	if (atomic_read(&catp->mmio_failed) || atomic_read(&catp->recovering))
		return -EIO;

	mutex_lock(&catp->mmio_lock);
	if (atomic_read(&catp->mmio_failed) || atomic_read(&catp->recovering)) {
		mutex_unlock(&catp->mmio_lock);
		return -EIO;
	}
	*value = readl(catp->hip_bar + offset);
	if (catp_mmio_read_failed(*value))
		catp_record_mmio_failure(catp, true, offset);
	mutex_unlock(&catp->mmio_lock);
	if (catp_mmio_read_failed(*value)) {
		catp_latch_mmio_failure(catp);
		return -EIO;
	}
	return 0;
}

static int catp_write_hip_register(struct catp_device *catp, u32 offset,
				   u32 value)
{
	u32 flush;
	int error;

	error = catp_read_hip_register(catp, offset, &flush);
	if (error)
		return error;
	mutex_lock(&catp->mmio_lock);
	if (atomic_read(&catp->mmio_failed)) {
		mutex_unlock(&catp->mmio_lock);
		return -EIO;
	}
	writel(value, catp->hip_bar + offset);
	flush = readl(catp->hip_bar + offset);
	if (catp_mmio_read_failed(flush))
		catp_record_mmio_failure(catp, true, offset);
	mutex_unlock(&catp->mmio_lock);
	if (atomic_read(&catp->mmio_failed)) {
		catp_latch_mmio_failure(catp);
		return -EIO;
	}
	return flush == value ? 0 : -EIO;
}

static void catp_store_event(struct catp_device *catp,
			     const struct catp_event *event)
{
	if (catp->event_history_count == CATP_EVENT_CAPACITY) {
		if (catp->event_history_dropped != U32_MAX)
			catp->event_history_dropped++;
	} else {
		catp->event_history_count++;
	}
	catp->event_history[catp->event_history_head] = *event;
	catp->event_history_head =
		(catp->event_history_head + 1) % CATP_EVENT_CAPACITY;
}

/* The driver is the sole serialized consumer of the card-resident queue. */
static int catp_drain_events(struct catp_device *catp)
{
	u32 count, rejected_before, rejected_after, head_check;
	struct catp_event event;
	bool changed = false;
	int drained = 0;
	int error = 0;

	mutex_lock(&catp->event_lock);
	while (drained < CATP_EVENT_CAPACITY) {
		error = catp_read_register(catp, CATP_EVENT_COUNT, &count);
		if (error || count == 0)
			break;
		if (count > CATP_EVENT_CAPACITY) {
			error = -EPROTO;
			break;
		}

		error = catp_read_register(catp, CATP_EVENT_HEAD, &event.sequence);
		if (!error)
			error = catp_read_register(catp, CATP_EVENT_HEAD + 4,
						  &event.timestamp);
		if (!error)
			error = catp_read_register(catp, CATP_EVENT_HEAD + 8,
						  &event.metadata);
		if (!error)
			error = catp_read_register(catp, CATP_EVENT_HEAD + 12,
						  &event.payload);
		if (!error)
			error = catp_read_register(catp, CATP_EVENT_HEAD, &head_check);
		if (error)
			break;
		if (head_check != event.sequence) {
			error = -EAGAIN;
			break;
		}

		error = catp_read_register(catp, CATP_EVENT_REJECTED,
					   &rejected_before);
		if (error)
			break;
		error = catp_write_register(catp, CATP_EVENT_ACK, event.sequence);
		if (error)
			break;
		error = catp_read_register(catp, CATP_EVENT_REJECTED,
					   &rejected_after);
		if (error)
			break;
		if (rejected_after != rejected_before) {
			error = -EIO;
			break;
		}
		error = catp_read_register(catp, CATP_EVENT_COUNT, &count);
		if (error)
			break;
		if (count > CATP_EVENT_CAPACITY) {
			error = -EPROTO;
			break;
		}
		if (count) {
			error = catp_read_register(catp, CATP_EVENT_HEAD, &head_check);
			if (error)
				break;
			if (head_check == event.sequence) {
				error = -EIO;
				break;
			}
		}

		catp_store_event(catp, &event);
		drained++;
		changed = true;
	}
	mutex_unlock(&catp->event_lock);

	if (changed)
		sysfs_notify(&catp->dev->kobj, NULL, "event_log");
	return error ? error : drained;
}

static ssize_t event_log_show(struct device *dev,
			      struct device_attribute *attr, char *buf)
{
	struct catp_device *catp = dev_get_drvdata(dev);
	size_t used = 0;
	u32 first, i;

	mutex_lock(&catp->event_lock);
	first = (catp->event_history_head + CATP_EVENT_CAPACITY -
		 catp->event_history_count) % CATP_EVENT_CAPACITY;
	for (i = 0; i < catp->event_history_count; i++) {
		const struct catp_event *event =
			&catp->event_history[(first + i) % CATP_EVENT_CAPACITY];

		used += sysfs_emit_at(buf, used, "%08x %08x %08x %08x\n",
				      event->sequence, event->timestamp,
				      event->metadata, event->payload);
	}
	mutex_unlock(&catp->event_lock);
	return used;
}
static DEVICE_ATTR_RO(event_log);

static ssize_t driver_events_dropped_show(struct device *dev,
					  struct device_attribute *attr,
					  char *buf)
{
	struct catp_device *catp = dev_get_drvdata(dev);
	ssize_t result;

	mutex_lock(&catp->event_lock);
	result = sysfs_emit(buf, "%u\n", catp->event_history_dropped);
	mutex_unlock(&catp->event_lock);
	return result;
}
static DEVICE_ATTR_RO(driver_events_dropped);

static ssize_t event_irq_count_show(struct device *dev,
				    struct device_attribute *attr, char *buf)
{
	struct catp_device *catp = dev_get_drvdata(dev);

	return sysfs_emit(buf, "%d\n", atomic_read(&catp->event_irq_count[0]) +
			  atomic_read(&catp->event_irq_count[1]));
}
static DEVICE_ATTR_RO(event_irq_count);

static ssize_t event_irq_vector_counts_show(struct device *dev,
					    struct device_attribute *attr,
					    char *buf)
{
	struct catp_device *catp = dev_get_drvdata(dev);

	return sysfs_emit(buf, "0:%d 1:%d\n",
			  atomic_read(&catp->event_irq_count[0]),
			  atomic_read(&catp->event_irq_count[1]));
}
static DEVICE_ATTR_RO(event_irq_vector_counts);

static ssize_t event_transport_show(struct device *dev,
				   struct device_attribute *attr, char *buf)
{
	struct catp_device *catp = dev_get_drvdata(dev);

	return sysfs_emit(buf, "%s\n",
			  READ_ONCE(catp->irq_active) ?
			  "msi-requested+watchdog-poll" : "polling");
}
static DEVICE_ATTR_RO(event_transport);

static ssize_t event_test_store(struct device *dev,
				struct device_attribute *attr,
				const char *buf, size_t count)
{
	struct catp_device *catp = dev_get_drvdata(dev);
	u32 token, queued, accepted_before, accepted_after;
	int error;

	error = kstrtou32(buf, 0, &token);
	if (error)
		return error;
	if (token != CATP_EVENT_TEST_MAGIC)
		return -EINVAL;

	mutex_lock(&catp->event_lock);
	error = catp_read_register(catp, CATP_EVENT_COUNT, &queued);
	if (!error && queued)
		error = -EBUSY;
	if (!error)
		error = catp_read_register(catp, CATP_EVENT_TEST_ACCEPTED,
					   &accepted_before);
	if (!error)
		error = catp_write_register(catp, CATP_EVENT_TEST, token);
	if (!error)
		error = catp_read_register(catp, CATP_EVENT_TEST_ACCEPTED,
					   &accepted_after);
	mutex_unlock(&catp->event_lock);

	if (error)
		return error;
	if (accepted_after == accepted_before)
		return -EBUSY;
	return count;
}
static DEVICE_ATTR_WO(event_test);

static void catp_event_poll_work(struct work_struct *work)
{
	struct catp_device *catp = container_of(to_delayed_work(work),
							struct catp_device,
							event_poll_work);
	int error;

	if (READ_ONCE(catp->removing))
		return;
	error = catp_drain_events(catp);
	if (error < 0 && !atomic_read(&catp->mmio_failed))
		dev_warn_ratelimited(catp->dev,
				     "event polling failed: %d\n", error);
	if (catp_event_poll_should_requeue(READ_ONCE(catp->removing),
					   atomic_read(&catp->mmio_failed)))
		schedule_delayed_work(&catp->event_poll_work,
				      msecs_to_jiffies(CATP_EVENT_POLL_MS));
}

static irqreturn_t catp_event_irq_thread(int irq, void *data)
{
	struct catp_irq_context *context = data;
	struct catp_device *catp = context->catp;
	int error;

	atomic_inc(&catp->event_irq_count[context->vector]);
	if (READ_ONCE(catp->removing))
		return IRQ_HANDLED;
	error = catp_drain_events(catp);
	if (error < 0) {
		if (catp_mmio_irq_error_needs_disable(
			    atomic_read(&catp->mmio_failed))) {
			WRITE_ONCE(catp->irq_active, false);
			disable_irq_nosync(irq);
			dev_err_ratelimited(catp->dev,
					    "event MSI drain failed (%d); switching to polling\n",
					    error);
		}
	}
	return IRQ_HANDLED;
}

static int catp_start_event_service(struct pci_dev *pdev,
				    struct catp_device *catp)
{
	int error;
	u16 command;

	if (polling_only) {
		dev_info(&pdev->dev,
			 "event queue using polling-only mode; MSI is disabled by module parameter\n");
	} else {
		error = pci_alloc_irq_vectors(pdev, 1, 1, PCI_IRQ_MSI);
		if (error == 1) {
			catp->irq_vectors_allocated = true;
			catp->irq[0] = pci_irq_vector(pdev, 0);
			catp->irq_context[0].catp = catp;
			catp->irq_context[0].vector = 0;
			error = request_threaded_irq(catp->irq[0], NULL,
						     catp_event_irq_thread, IRQF_ONESHOT,
						     "catapult-event", &catp->irq_context[0]);
			if (!error)
				catp->irq_requested[0] = true;
			if (!error) {
				error = catp_read_hip_register(catp, CATP_HIP_IRQ_ENABLE,
							       &catp->saved_hip_irq_enable);
				if (!error) {
					catp->hip_irq_enable_saved = true;
					error = catp_write_hip_register(catp,
							CATP_HIP_IRQ_ENABLE,
							catp->saved_hip_irq_enable |
							CATP_HIP_EVENT_IRQ);
				}
			}
			if (!error) {
				pci_set_master(pdev);
				atomic_set(&catp->bus_master_enabled, 1);
				error = pci_read_config_word(pdev, PCI_COMMAND, &command);
				if (error != PCIBIOS_SUCCESSFUL ||
				    !(command & PCI_COMMAND_MASTER))
					error = -EIO;
			}
			if (!error) {
				WRITE_ONCE(catp->irq_active, true);
				dev_info(&pdev->dev,
					 "event queue using MSI message 0 (HIP source bit 1); DMA engine verified idle; polling watchdog active\n");
			} else {
				WRITE_ONCE(catp->irq_active, false);
				if (atomic_xchg(&catp->bus_master_enabled, 0))
					pci_clear_master(pdev);
				if (catp->hip_irq_enable_saved &&
				    !atomic_read(&catp->mmio_failed)) {
					catp_write_hip_register(catp, CATP_HIP_IRQ_ENABLE,
							catp->saved_hip_irq_enable);
					catp->hip_irq_enable_saved = false;
				}
				if (catp->irq_requested[0]) {
					free_irq(catp->irq[0], &catp->irq_context[0]);
					catp->irq_requested[0] = false;
				}
				pci_free_irq_vectors(pdev);
				catp->irq_vectors_allocated = false;
				dev_warn(&pdev->dev,
					 "MSI setup failed (%d); using polling\n", error);
			}
		} else {
			if (error >= 0) {
				pci_free_irq_vectors(pdev);
				error = -ENOSPC;
			}
			dev_info(&pdev->dev,
				 "single MSI vector unavailable (%d); using event polling\n",
				 error);
		}
	}

	if (!atomic_read(&catp->mmio_failed))
		schedule_delayed_work(&catp->event_poll_work,
				      msecs_to_jiffies(CATP_EVENT_POLL_MS));
	return atomic_read(&catp->mmio_failed) ? -EIO : 0;
}

static void catp_stop_event_service(struct catp_device *catp,
				    bool restore_irq_mask)
{
	cancel_delayed_work_sync(&catp->event_poll_work);
	WRITE_ONCE(catp->irq_active, false);
	if (restore_irq_mask && catp->hip_irq_enable_saved &&
	    !atomic_read(&catp->mmio_failed) && !atomic_read(&catp->recovering))
		catp_write_hip_register(catp, CATP_HIP_IRQ_ENABLE,
					catp->saved_hip_irq_enable);
	catp->hip_irq_enable_saved = false;
	if (catp->irq_requested[0]) {
		free_irq(catp->irq[0], &catp->irq_context[0]);
		catp->irq_requested[0] = false;
	}
	if (catp->irq_vectors_allocated) {
		pci_free_irq_vectors(catp->pdev);
		catp->irq_vectors_allocated = false;
	}
}

static pci_ers_result_t catp_error_detected(struct pci_dev *pdev,
						 pci_channel_state_t state)
{
	struct catp_device *catp = pci_get_drvdata(pdev);

	atomic_set(&catp->recovering, 1);
	atomic_set(&catp->mmio_failed, 1);
	catp_stop_event_service(catp, false);
	/* Let any in-flight read-only sysfs transaction finish before returning. */
	mutex_lock(&catp->mmio_lock);
	mutex_unlock(&catp->mmio_lock);

	if (state == pci_channel_io_perm_failure) {
		dev_err(&pdev->dev, "PCIe channel permanently failed; driver quiesced\n");
		return catp_pci_error_action(1) == CATP_RECOVERY_DISCONNECT ?
			PCI_ERS_RESULT_DISCONNECT : PCI_ERS_RESULT_NONE;
	}

	/* The FPGA image and HIP state cannot be trusted after a channel error. */
	pci_disable_device(pdev);
	dev_warn(&pdev->dev, "PCIe channel error; requesting reset before reuse\n");
	return catp_pci_error_action(0) == CATP_RECOVERY_NEED_RESET ?
		PCI_ERS_RESULT_NEED_RESET : PCI_ERS_RESULT_DISCONNECT;
}

static pci_ers_result_t catp_slot_reset(struct pci_dev *pdev)
{
	struct catp_device *catp = pci_get_drvdata(pdev);
	u16 vendor, device, command;
	u32 bar0, bar2;
	bool identity_ok, bars_ok, abi_ok, dma_idle, device_enabled = false;
	int error;

	if (pci_enable_device_mem(pdev))
		goto failed;
	device_enabled = true;
	pci_restore_state(pdev);
	/* The probe snapshot was saved with BME clear; enforce that before MMIO. */
	pci_clear_master(pdev);
	atomic_set(&catp->bus_master_enabled, 0);
	if (!pci_device_is_present(pdev))
		goto failed;

	identity_ok = pci_read_config_word(pdev, PCI_VENDOR_ID, &vendor) ==
						PCIBIOS_SUCCESSFUL &&
		      pci_read_config_word(pdev, PCI_DEVICE_ID, &device) ==
						PCIBIOS_SUCCESSFUL &&
	      vendor == CATP_VENDOR_ID && device == CATP_DEVICE_ID &&
	      pdev->class == CATP_CLASS_CODE;
	bars_ok = (pci_resource_flags(pdev, CATP_BAR) & IORESOURCE_MEM) &&
		  !(pci_resource_flags(pdev, CATP_BAR) & IORESOURCE_PREFETCH) &&
		  pci_resource_len(pdev, CATP_BAR) == catp->bar0_size &&
		  (pci_resource_flags(pdev, CATP_HIP_BAR) & IORESOURCE_MEM) &&
		  !(pci_resource_flags(pdev, CATP_HIP_BAR) & IORESOURCE_PREFETCH) &&
		  pci_resource_len(pdev, CATP_HIP_BAR) == CATP_HIP_BAR_SIZE &&
		  pci_read_config_dword(pdev, PCI_BASE_ADDRESS_0, &bar0) ==
						PCIBIOS_SUCCESSFUL &&
		  pci_read_config_dword(pdev, PCI_BASE_ADDRESS_0 + 8, &bar2) ==
						PCIBIOS_SUCCESSFUL &&
		  (bar0 & PCI_BASE_ADDRESS_MEM_MASK) ==
						(u32)pci_resource_start(pdev, CATP_BAR) &&
		  (bar2 & PCI_BASE_ADDRESS_MEM_MASK) ==
						(u32)pci_resource_start(pdev, CATP_HIP_BAR);
	error = pci_read_config_word(pdev, PCI_COMMAND, &command);
	if (error != PCIBIOS_SUCCESSFUL ||
	    (command & (PCI_COMMAND_MASTER | PCI_COMMAND_MEMORY)) !=
						PCI_COMMAND_MEMORY)
		goto failed;

	/* A reset may reload a different image; accept only the known ABI and idle DMA. */
	abi_ok = !catp_validate_abi_recovery(catp);
	dma_idle = !catp_validate_dma_idle_recovery(catp);
	if (!catp_pci_recovery_valid(identity_ok, bars_ok, abi_ok, dma_idle))
		goto failed;

	atomic_set(&catp->mmio_failed, 0);
	atomic_set(&catp->mmio_fault_handled, 0);
	dev_info(&pdev->dev, "PCIe reset recovered; ABI validated with DMA disabled\n");
	return PCI_ERS_RESULT_RECOVERED;

failed:
	atomic_set(&catp->mmio_failed, 1);
	if (device_enabled) {
		pci_clear_master(pdev);
		pci_disable_device(pdev);
	}
	dev_err(&pdev->dev, "PCIe reset did not restore a validated idle endpoint\n");
	return PCI_ERS_RESULT_DISCONNECT;
}

static void catp_resume(struct pci_dev *pdev)
{
	struct catp_device *catp = pci_get_drvdata(pdev);
	int error;

	atomic_set(&catp->recovering, 0);
	error = catp_start_event_service(pdev, catp);
	if (error)
		dev_err(&pdev->dev,
			"event service restart failed (%d); device remains quiesced\n",
			error);
}

static const struct pci_error_handlers catp_error_handlers = {
	.error_detected = catp_error_detected,
	.slot_reset = catp_slot_reset,
	.resume = catp_resume,
};

#define CATP_READONLY_ATTRIBUTE(_name, _offset) \
	static ssize_t _name##_show(struct device *dev, \
				    struct device_attribute *attr, char *buf) \
	{ \
		struct catp_device *catp = dev_get_drvdata(dev); \
		u32 value; \
		int error = catp_read_register(catp, (_offset), &value); \
		if (error) \
			return error; \
		return sysfs_emit(buf, "0x%08x\n", value); \
	} \
	static DEVICE_ATTR_RO(_name)

CATP_READONLY_ATTRIBUTE(abi_version, CATP_ABI_VERSION);
CATP_READONLY_ATTRIBUTE(image_id, 0x020);
CATP_READONLY_ATTRIBUTE(health, CATP_GLOBAL_STATUS);
CATP_READONLY_ATTRIBUTE(usable_pages, 0x304);
CATP_READONLY_ATTRIBUTE(bad_pages, CATP_BAD_PAGES);
CATP_READONLY_ATTRIBUTE(event_count, CATP_EVENT_COUNT);
CATP_READONLY_ATTRIBUTE(events_dropped, CATP_EVENT_DROPPED);
CATP_READONLY_ATTRIBUTE(events_rejected, CATP_EVENT_REJECTED);
CATP_READONLY_ATTRIBUTE(event_next_sequence, CATP_EVENT_SEQUENCE);

static struct attribute *catp_attributes[] = {
	&dev_attr_abi_version.attr,
	&dev_attr_image_id.attr,
	&dev_attr_health.attr,
	&dev_attr_usable_pages.attr,
	&dev_attr_bad_pages.attr,
	&dev_attr_event_count.attr,
	&dev_attr_events_dropped.attr,
	&dev_attr_events_rejected.attr,
	&dev_attr_event_next_sequence.attr,
	&dev_attr_event_log.attr,
	&dev_attr_driver_events_dropped.attr,
	&dev_attr_event_irq_count.attr,
	&dev_attr_event_irq_vector_counts.attr,
	&dev_attr_event_transport.attr,
	&dev_attr_event_test.attr,
	NULL,
};

static const struct attribute_group catp_attribute_group = {
	.attrs = catp_attributes,
};

static int catp_validate_abi_mode(struct catp_device *catp, bool recovery)
{
	static const u32 offsets[] = {
		CATP_MAGIC, CATP_HEADER_LENGTH,
		CATP_WINDOW_LENGTH, CATP_DIRECTORY_OFF, CATP_DIRECTORY_COUNT,
		CATP_DIRECTORY_STRIDE, CATP_EVENT_OFFSET, CATP_EVENT_LENGTH, 0x01c,
	};
	u32 expected[] = {
		CATP_MAGIC_VALUE, 64, 0, 0x100, 9,
		16, 0x400, 16, CATP_GLOBAL_STATUS,
	};
	u32 value, version, header_bytes, window_bytes;
	unsigned int i;
	int error;
	error = recovery ? catp_read_register_recovery(catp, CATP_ABI_VERSION, &version) :
		catp_read_register(catp, CATP_ABI_VERSION, &version);
	if (error)
		return error;
	if (version < CATP_ABI_0_3 || version > CATP_ABI_0_11)
		return -ENODEV;
	error = recovery ? catp_read_register_recovery(catp, CATP_HEADER_LENGTH,
							       &header_bytes) :
		catp_read_register(catp, CATP_HEADER_LENGTH, &header_bytes);
	if (error)
		return error;
	error = recovery ? catp_read_register_recovery(catp, CATP_WINDOW_LENGTH,
							       &window_bytes) :
		catp_read_register(catp, CATP_WINDOW_LENGTH, &window_bytes);
	if (error)
		return error;
	if (!catp_control_header_valid(version, header_bytes, window_bytes,
				       (unsigned int)catp->bar0_size))
		return -ENODEV;
	expected[2] = window_bytes;

	for (i = 0; i < ARRAY_SIZE(offsets); i++) {
		error = recovery ? catp_read_register_recovery(catp, offsets[i], &value) :
			catp_read_register(catp, offsets[i], &value);
		if (error)
			return error;
		if (value != expected[i])
			return -ENODEV;
	}
	catp->abi_version = version;
	return 0;
}

static int catp_validate_abi(struct catp_device *catp)
{
	return catp_validate_abi_mode(catp, false);
}

static int catp_validate_abi_recovery(struct catp_device *catp)
{
	return catp_validate_abi_mode(catp, true);
}

static int catp_validate_dma_idle_mode(struct catp_device *catp, bool recovery)
{
	static const u32 offsets[] = {
		CATP_DMA_STATUS, CATP_DMA_READ_ADDR, CATP_DMA_WRITE_ADDR,
		CATP_DMA_LENGTH, CATP_DMA_CONTROL,
	};
	u32 values[ARRAY_SIZE(offsets)];
	unsigned int i;
	int error;

	for (i = 0; i < ARRAY_SIZE(offsets); i++) {
		error = recovery ?
			catp_read_hip_register_recovery(catp, offsets[i], &values[i]) :
			catp_read_hip_register(catp, offsets[i], &values[i]);
		if (error)
			return error;
	}
	if ((values[0] & 0x2) || values[1] || values[2] || values[3] ||
	    values[4] != CATP_DMA_RESET_VALUE)
		return -EBUSY;
	return 0;
}

static int catp_validate_dma_idle(struct catp_device *catp)
{
	return catp_validate_dma_idle_mode(catp, false);
}

static int catp_validate_dma_idle_recovery(struct catp_device *catp)
{
	return catp_validate_dma_idle_mode(catp, true);
}

static int catp_probe(struct pci_dev *pdev, const struct pci_device_id *id)
{
	struct catp_device *catp;
	resource_size_t bar_length;
	u16 command;
	bool original_memory_decode;
	int error;

	if (pdev->class != CATP_CLASS_CODE)
		return -ENODEV;
	if (!(pci_resource_flags(pdev, CATP_BAR) & IORESOURCE_MEM) ||
	    (pci_resource_flags(pdev, CATP_BAR) & IORESOURCE_PREFETCH))
		return -ENODEV;
	bar_length = pci_resource_len(pdev, CATP_BAR);
	if (bar_length < CATP_BAR_MIN_SIZE || bar_length > CATP_BAR_MAX_SIZE ||
	    !is_power_of_2(bar_length))
		return -ENODEV;
	if (!(pci_resource_flags(pdev, CATP_HIP_BAR) & IORESOURCE_MEM) ||
	    (pci_resource_flags(pdev, CATP_HIP_BAR) & IORESOURCE_PREFETCH) ||
	    pci_resource_len(pdev, CATP_HIP_BAR) != CATP_HIP_BAR_SIZE)
		return -ENODEV;
	error = pci_read_config_word(pdev, PCI_COMMAND, &command);
	if (error != PCIBIOS_SUCCESSFUL)
		return -EIO;
	if (command & PCI_COMMAND_MASTER)
		return -EBUSY;
	original_memory_decode = !!(command & PCI_COMMAND_MEMORY);

	error = pci_enable_device_mem(pdev);
	if (error)
		return error;
	error = pci_request_regions(pdev, "catapult-control");
	if (error)
		goto err_disable;

	catp = devm_kzalloc(&pdev->dev, sizeof(*catp), GFP_KERNEL);
	if (!catp) {
		error = -ENOMEM;
		goto err_regions;
	}
	catp->irq_context = devm_kcalloc(&pdev->dev, 2,
					 sizeof(*catp->irq_context), GFP_KERNEL);
	if (!catp->irq_context) {
		error = -ENOMEM;
		goto err_regions;
	}
	mutex_init(&catp->mmio_lock);
	mutex_init(&catp->event_lock);
	atomic_set(&catp->mmio_failed, 0);
	atomic_set(&catp->recovering, 0);
	atomic_set(&catp->mmio_fault_handled, 0);
	atomic_set(&catp->bus_master_enabled, 0);
	INIT_DELAYED_WORK(&catp->event_poll_work, catp_event_poll_work);
	atomic_set(&catp->event_irq_count[0], 0);
	atomic_set(&catp->event_irq_count[1], 0);
	catp->dev = &pdev->dev;
	catp->pdev = pdev;
	catp->bar0_size = bar_length;
	catp->restore_memory_decode = original_memory_decode;
	catp->bar0 = pci_iomap(pdev, CATP_BAR, bar_length);
	if (!catp->bar0) {
		error = -ENOMEM;
		goto err_regions;
	}
	catp->hip_bar = pci_iomap(pdev, CATP_HIP_BAR, CATP_HIP_BAR_SIZE);
	if (!catp->hip_bar) {
		error = -ENOMEM;
		goto err_iounmap;
	}
	error = catp_validate_abi(catp);
	if (error)
		goto err_iounmap;
	error = catp_validate_dma_idle(catp);
	if (error)
		goto err_iounmap;

	/* MSI needs BME; enable it later only after the DMA engine passes idle checks. */
	error = pci_read_config_word(pdev, PCI_COMMAND, &command);
	if (error != PCIBIOS_SUCCESSFUL || (command & PCI_COMMAND_MASTER)) {
		error = -EIO;
		goto err_iounmap;
	}
	/*
	 * Make error recovery restore the validated memory-decode-only state.
	 * Save this before MSI setup can enable bus mastering.
	 */
	error = pci_save_state(pdev);
	if (error)
		goto err_iounmap;

	pci_set_drvdata(pdev, catp);
	error = sysfs_create_group(&pdev->dev.kobj, &catp_attribute_group);
	if (error)
		goto err_iounmap;
	error = catp_start_event_service(pdev, catp);
	if (error) {
		sysfs_remove_group(&pdev->dev.kobj, &catp_attribute_group);
		goto err_iounmap;
	}

	dev_info(&pdev->dev,
		 "bound to experimental CATP ABI 0.%u; DMA engine idle, events serialized\n",
		 catp->abi_version);
	return 0;

err_iounmap:
	pci_set_drvdata(pdev, NULL);
	if (catp->hip_bar)
		pci_iounmap(pdev, catp->hip_bar);
	pci_iounmap(pdev, catp->bar0);
err_regions:
	pci_release_regions(pdev);
err_disable:
	pci_disable_device(pdev);
	catp_restore_command(pdev, original_memory_decode);
	return error;
}

static void catp_remove(struct pci_dev *pdev)
{
	struct catp_device *catp = pci_get_drvdata(pdev);

	WRITE_ONCE(catp->removing, true);
	catp_stop_event_service(catp, true);
	if (atomic_xchg(&catp->bus_master_enabled, 0))
		pci_clear_master(pdev);
	if (catp->irq_vectors_allocated)
		pci_free_irq_vectors(pdev);
	sysfs_remove_group(&pdev->dev.kobj, &catp_attribute_group);
	pci_iounmap(pdev, catp->hip_bar);
	pci_iounmap(pdev, catp->bar0);
	pci_release_regions(pdev);
	pci_disable_device(pdev);
	catp_restore_command(pdev, catp->restore_memory_decode);
}

static const struct pci_device_id catp_ids[] = {
	{ PCI_DEVICE(CATP_VENDOR_ID, CATP_DEVICE_ID) },
	{ }
};
MODULE_DEVICE_TABLE(pci, catp_ids);

static struct pci_driver catp_driver = {
	.name = "catapult-control",
	.id_table = catp_ids,
	.probe = catp_probe,
	.remove = catp_remove,
	.err_handler = &catp_error_handlers,
};
module_pci_driver(catp_driver);

MODULE_DESCRIPTION("Control and serialized event driver for the X930613 bring-up image");
MODULE_LICENSE("GPL");
