# Kernel control-driver bind check — 2026-10-23

## Source result

The lab control/event driver rejected ABI 0.7–0.11 and required a 4 KiB BAR.
It now accepts only documented ABI minors 0.3–0.11 and requires the mapped BAR
size to match the advertised window: 4 KiB for 0.3–0.8, 8 KiB for 0.9, and
16 KiB for 0.10–0.11. Reads and writes use the mapped size for bounds checks.
Host tests cover each supported size and reject mismatched or unknown versions.
The module builds against Linux 6.12 headers.

## Live host result

Target: `0000:02:00.0`, `1172:0001`, class `ff0000`; BAR0 is 4 KiB and BAR2 is
32 KiB. The function was unbound and disabled before the check. The Adaptec
controller remained `0000:01:00.0` on `aacraid`; `<host-storage>` remained
mounted.

The first module build passed probe but then read all ones from the HIP register
path while setting up MSI. It cleared bus mastering, yet incorrectly returned
probe success and printed an unchecked `0xffffffff` ABI read as a version.
Sysfs reads returned `EIO`. The module was removed. The driver now records the
failing BAR and offset and fails probe on an MMIO fault.

The retry failed closed before binding: ABI-version read at BAR0+`0x004`
returned all ones. The module was removed. At that point the endpoint remained
enumerated, the root link was Gen1 x8 active, BAR memory decode was off and the
driver was unbound. The sequence did not establish why this BAR0 read failed or
whether the first probe caused it.

## Recovery and bounded readback

The exact rollback image was found at
`<archive>`.
Its SHA-256 is
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`, matching
the prior reviewed recovery record. Quartus confirmed JTAG device
`029070DD` and successful volatile SRAM configuration. No flash or EEPROM was
written.

The first recovery scan did not find the endpoint. PCI config showed the root
port's Link Disable bit set (`LnkCtl=0x50`) and no active link. Restoring its
saved Link Control value (`0x40`), holding the root port on, then rescanning
restored the endpoint. The reason Link Disable was set after the first scan is
unknown. It returned at Gen1 x2; immediately before the recovery attempt it
had been Gen1 x8. The link-width change is real, but its cause is unknown.

With the endpoint unbound, PCI command register initially `0x0`, and bus
mastering off, one 64-byte BAR0 read returned CATP magic, ABI 0.7, a 64-byte
header and a 4-KiB advertised window. The existing guarded full-window reader
then captured BAR0 and reported image `0x02000003`, `READY`, application-ready,
degraded DDR, 3 bad pages and 1,048,573 usable pages. Five startup health events
were present and left queued; no event-test command was sent. The reader restored
the PCI command register to `0x0`.

Three read-only BAR2 words returned HIP interrupt status `0x2`, interrupt mask
`0x0`, and DMA status `0x0` at offsets `0x40`, `0x50`, and `0x4000`. PCI
memory decode was temporarily enabled for the reads, then restored; BME stayed
off. This confirms those mappings responded after recovery. It does not explain
the earlier all-ones read at BAR2+`0x50` or the later BAR0 fault.

One root-port retrain request self-cleared normally but did not change the
negotiated width. Root and endpoint remain at Gen1 x2; endpoint Link Capability
reports x8 maximum and Link Status reports x2 downgraded. No second retrain was
attempted.

## Kernel-driver retry

After the bounded BAR reads, one fail-closed retry with the default MSI path
again failed at kernel `readl()` of BAR2+`0x50`. A diagnostic `polling_only=1`
module option was then added; it skips MSI vector allocation and leaves the
default behavior unchanged. The rebuilt module passed the Linux 6.12 compile
and the full `SIM_JOBS=8 make check` suite. Its single polling-only bind attempt
failed earlier, at kernel `readl()` of BAR0+`0x004`. Thus MSI allocation alone
does not explain the failure.

Immediately before those attempts, guarded userspace mappings read ABI 0.7 from
BAR0 and `0x0` from BAR2+`0x50`; after both failed probes the endpoint still
enumerated, root link remained Gen1 x2, PCI command returned to `0x0`, BME was
off, and the driver was unloaded. The Adaptec and mount remained intact. No
event-test command or DMA request was issued. At that stage the failures looked
like a difference between kernel and sysfs BAR access. Later controlled tests
showed that both paths and the combined kernel setup can read the BARs when the
link is stable. The original trigger remains unknown.

At that check, the root-port AER status displayed `CmpltTO+` and endpoint-
visible nonfatal status. Their origin was not established. The Adaptec remained
bound to `aacraid` and `<host-storage>` remained mounted. The experimental
driver remained unloaded and the FPGA remained unbound. No event-test command
or DMA request was issued.

## One-purpose kernel mapping probe and follow-up

A temporary read-only kernel module then checked BAR0 offsets `0x0` and `0x4`
and BAR2 offsets `0x40`, `0x50`, and `0x4000` using `pci_enable_device_mem()`,
`pci_request_regions()`, `pci_iomap()`, and `readl()`. Every MMIO read returned
`0xffffffff`. During cleanup, PCI config reads also returned all ones, so the
module could not verify its attempt to restore command `0x0000`. Its printed
`BME=1` was derived from that all-ones config value and is not evidence that
the FPGA accepted bus mastering. The probe sent no BAR writes, enabled no MSI,
and issued no DMA. This is evidence of a transient loss of PCIe completion or
configuration access during/after the kernel MMIO sequence; it does not prove
which operation caused it. The temporary probe source was not retained.

A later status check found the endpoint and root port responding again. Both
reported Gen1 x8, endpoint PCI command was `0x0000`, the function was unbound,
and the Adaptec remained on `aacraid` with `<host-storage>` mounted. A fresh
single guarded userspace BAR0 capture, with temporary memory decode and exact
command restoration, again decoded ABI 0.7, image `0x02000003`, `READY`, and
application-ready with 3 bad DDR pages. It recorded 4 queued health events;
the earlier capture recorded 5, and this count difference is not explained.
The capture SHA-256 is `616a38840af8ef2cbcc031bdb0613b45a7e26a8f49843002a5651d152d6d5413`.
The raw capture and PCI status snapshot are in
`<archive>`.

The Linux 6.12 mapping source comparison does not show a simple cache-mode
mismatch. Generic `pci_iomap()` calls `ioremap()` for a memory BAR. On x86,
`ioremap()` selects UC-minus. This host's sysfs PCI resource mmap uses the
generic PCI mmap helper; it applies `pgprot_device()` and `io_remap_pfn_range()`.
The installed x86 headers define `pgprot_device` through `pgprot_noncached`,
which also selects UC-minus. This is source evidence for the host mapping
attributes, not a live page-table measurement. The mappings use distinct
kernel/user virtual paths, but their cache mode is the same. See upstream
Linux [PCI iomap](https://github.com/torvalds/linux/blob/v6.12/drivers/pci/iomap.c),
[PCI mmap](https://github.com/torvalds/linux/blob/v6.12/drivers/pci/mmap.c),
and [x86 ioremap](https://github.com/torvalds/linux/blob/v6.12/arch/x86/mm/ioremap.c).

## Controlled kernel reads and driver binding

Linux 6.12 source and installed x86 headers show that `pci_iomap()` and the
sysfs PCI resource mmap use UC-minus on this host. A cache-mode difference is
not supported. A userspace C probe issued exact 32-bit loads from BAR0+`0x0`
and BAR0+`0x4`; it read the CATP magic and ABI 7 and restored PCI command to
`0x0000`. Separate kernel probes then succeeded for `ioremap()`/`readl()`,
`pci_enable_device_mem()` plus `ioremap()`/`readl()`, and
`pci_request_regions()` plus `ioremap()`/`readl()`. A combined read-only probe
using `pci_enable_device_mem()`, `pci_request_regions()`, `pci_iomap()` and
`readl()` read BAR0+`0x0`=`0x50544143`, BAR0+`0x4`=`7`, BAR2+`0x40`=`2`,
BAR2+`0x50`=`0`, and BAR2+`0x4000`=`0`. These probes had BME and MSI off and
sent no BAR writes, DMA requests, or event acknowledgments. The combined
probe's `pci_disable_device()` left command at `0x0002`; the harness explicitly
restored and verified `0x0000` with BME clear.

One default MSI bind attempt with startup events queued failed at BAR2+`0x50`
while setting up the HIP interrupt mask. The following guarded BAR0 capture
rejected the ABI header. PCI config still responded, and root AER showed
`CmpltTO+`. For recovery, the exact ABI 0.7 SOF was reloaded through volatile
JTAG SRAM. That reload reset the endpoint BAR registers to zero while Linux
retained the old assignments, so the guarded reader refused BAR access. Linux
then removed and rescanned only `0000:02:00.0`, reassigning BAR0 at
`0xfb708000` and BAR2 at `0xfb700000`. After 30 seconds the guarded reader
reported `READY`, 3 bad pages, 1,048,573 usable pages, and five new startup
events. No flash or EEPROM was written. The Adaptec and RAID mount stayed up.

The driver then bound in `polling_only=1` mode at Gen1 x8. It retained all five
startup records in its host `event_log`, with zero IRQs and BME off. The event
log is saved at
`<archive>`.
After clean module removal, a guarded BAR0 capture reported `READY` and an
empty event queue. The default MSI mode then bound successfully. Linux reports
MSI enabled, event transport `msi-requested+watchdog-poll`, IRQ count zero, and
an empty host event log. PCI command is `0x0406` (memory decode, bus mastering,
and INTx disabled); the driver verified the DMA engine idle and issued no DMA
request. The driver remains bound in this mode.

With the queue empty, one documented `event_test` request was sent through the
root-only sysfs attribute using key `0x54534554`. The driver checked that the
queue was empty, verified that the accepted-request counter advanced, and
drained the generated record. `event_irq_count` changed from 0 to 1, with
vector counts changing from `0:0 1:0` to `0:1 1:0`. The retained host record
was sequence 5, event type `0xfe`, payload `0x45565454` (`EVTT`). This confirms
actual MSI delivery and event draining for the exact ABI 0.7 image on this
host. The test submits no DMA and does not touch DDR, management pins, or
persistent storage. Before/after endpoint and root-port `lspci -vv` snapshots
are byte-identical; the root port's sticky AER and Device Status flags were
already present and were not cleared. Captures and hashes are in
`<archive>`.

At the latest config-only check, the endpoint and root link were Gen1 x8 and
the Adaptec remained bound with `<host-storage>` mounted. Endpoint `DevSta`
was clear. Root-port AER still showed sticky `SDES+`, `CmpltTO+`, and `RxErr+`,
with no header log or error source. Their origin is unknown; no W1C status was
cleared. Full records, kernel logs, and hashes are in
`<archive>`.

## Next check

The control driver now binds in MSI mode on the exact ABI 0.7 image at Gen1 x8.
Its DMA engine is idle and no DMA request has been issued. The earlier all-ones
BAR failures were transient or state-dependent; the exact trigger remains
unknown. Next inspect the recovered DMA contract and implement the smallest
host DMA-API queue path with explicit bounds, completion, timeout, cancellation
and reset ownership before any live transfer. The root port still reports
sticky `SDES+`, `CmpltTO+`, and `RxErr+`; do not clear these status bits until
their origin and capture plan are reviewed. Keep the saved polling-mode event
log and exact recovery SOF.
