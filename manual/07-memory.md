# DDR3 memory service

The installed memory parts are H5TC4G83BFR-PBA.
Nine x8 DDR3L devices provide a 72-bit physical interface.
The application data width is 64 bits with ECC.
The data capacity is 4 GiB before bad-page exclusions.

CONFIRMED on this card: full-capacity address-signature and March C-minus tests complete.
Repeated failures occur in the `0x70000000` through `0x7fffffff` region.
The physical cause remains UNKNOWN.
The evidence does not prove that U54 alone is defective.

The card must qualify memory before application READY.
Use the card's own qualification logic, not a host-maintained fixed exclusion list.
The page size is 4,096 bytes.
There are 1,048,576 pages.
The bad-page bitmap occupies 128 KiB before implementation overhead.

Observed startups exclude two to four pages.
The map can change between starts.
Do not copy the development card's page numbers to another card.
Do not assume a previously healthy page remains healthy indefinitely.

The service combines these functions:

| Function | Contract |
| --- | --- |
| Startup qualifier | Test memory and record failures before access becomes available. |
| Bad-page map | Deny pages excluded at startup or retired later. |
| Allocator | Grant healthy pages and record the owning client. |
| Access guard | Reject unallocated pages and the wrong owner before DDR issue. |
| Runtime fault manager | Contain a fatal error and coordinate retirement with active clients. |

CONFIRMED in simulation: ownership rejection, runtime retirement, backpressure, and client-drain cases pass.
CONFIRMED on this card: a healthy unallocated-page read returns zero with error 4.
An owned-page read then recovers.
Actual runtime DBE retirement and scrub policy still need hardware qualification.

CONFIRMED in paired Icarus and Verilator simulation: an application example consumes a fatal read and retains its page, generation, and reason.
It waits for application acknowledgement and committed retirement before requesting a replacement.
It verifies three full-page passes and preserves another client's data.
Repeated failures stop cleanly at allocator exhaustion.
Silent corruption stops without a false retirement.
The example is not in the accepted SOF.
It does not recover old application contents or qualify physical DBE injection, sessions, or scrub.
See the [simulation and RTL](../README.md) and its [evidence record](../evidence/ddr-application-recovery/findings.json).

ABI 0.7 allocations are monotonic.
That ABI has no free, window-disable, or session-generation command.
A reload invalidates all earlier allocations.
Applications must report unrecoverable data loss.
Do not claim data recovery without a verified replica.

The PBA grade permits up to 800 MHz memory clock, or 1,600 MT/s.
Do not retain the older 1,066.667-MHz maximum parameter for this grade.
The actual operating frequency is image-specific.
CONFIRMED from our timing reports: our images run the memory clock at 800 MHz, DDR3-1600, with a 200-MHz AFI clock.
That is 512 bits per AFI cycle, or 12.8 GB/s peak, already the devices' maximum.

Evidence: [reliability service](../docs/DDR_RELIABILITY.md), [memory records](../docs/CONFIGURATION_AND_DDR.md), and [unallocated read](../docs/ENGINEERING_2026-10-17_DDR_UNOWNED_READ.md).
