/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef CATAPULT_CONTROL_FAULT_H
#define CATAPULT_CONTROL_FAULT_H

/* Pure policy helpers shared by the kernel driver and its host-only test. */
enum catp_fault_action {
	CATP_FAULT_STOP_EVENTS = 1U << 0,
	CATP_FAULT_DISABLE_IRQ = 1U << 1,
	CATP_FAULT_CLEAR_BME = 1U << 2,
};

enum catp_recovery_action {
	CATP_RECOVERY_NEED_RESET,
	CATP_RECOVERY_DISCONNECT,
};

/* Window sizes published by the control ABI and offline host decoder. */
static inline unsigned int catp_control_window_bytes(unsigned int abi_minor)
{
	if (abi_minor >= 3 && abi_minor <= 8)
		return 4096;
	if (abi_minor == 9)
		return 8192;
	if (abi_minor == 10 || abi_minor == 11)
		return 16384;
	return 0;
}

static inline int catp_control_header_valid(unsigned int abi_minor,
					    unsigned int header_bytes,
					    unsigned int window_bytes,
					    unsigned int mapped_bytes)
{
	unsigned int expected = catp_control_window_bytes(abi_minor);

	return expected && header_bytes == 64 && window_bytes == expected &&
		mapped_bytes == expected;
}

static inline enum catp_recovery_action
catp_pci_error_action(int permanent_failure)
{
	return permanent_failure ? CATP_RECOVERY_DISCONNECT :
		CATP_RECOVERY_NEED_RESET;
}

static inline int catp_pci_recovery_valid(int identity_ok, int bars_ok,
					 int abi_ok, int dma_idle)
{
	return identity_ok && bars_ok && abi_ok && dma_idle;
}

static inline int catp_mmio_read_failed(unsigned int value)
{
	return value == 0xffffffffU;
}

/* Called only by the winner of the driver's atomic first-fault latch. */
static inline unsigned int catp_mmio_failure_actions(int irq_requested,
							     int bus_master_enabled)
{
	unsigned int actions = CATP_FAULT_STOP_EVENTS;

	if (irq_requested)
		actions |= CATP_FAULT_DISABLE_IRQ;
	if (bus_master_enabled)
		actions |= CATP_FAULT_CLEAR_BME;
	return actions;
}

static inline int catp_mmio_irq_error_needs_disable(int mmio_failed)
{
	/* The MMIO-fault latch already disabled this vector exactly once. */
	return !mmio_failed;
}

static inline int catp_event_poll_should_requeue(int removing, int mmio_failed)
{
	return !removing && !mmio_failed;
}

#endif
