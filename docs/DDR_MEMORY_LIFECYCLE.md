# Card-side memory lifecycle

## Current increment

The application must handle memory loss on the card. A host driver is not the
retirement mechanism. The shared allocator, ownership guard, access guard,
bad-page map and runtime fault manager provide the underlying service.
This increment adds a synthesizable application example and tightens the
fatal-read response. It does not complete the production lifecycle.

**CONFIRMED in Icarus and Verilator:** a disposable-data application detects a
fatal read, consumes its error response, retains a loss notification, waits for
both application acknowledgement and retirement confirmation, then requests a
new healthy page. It initializes and verifies that new page from scratch.
Another client's allocation remains readable while the first application is
waiting for acknowledgement and after recovery. The retired page is rejected
before another EMIF command can reach it.

This is simulation evidence using the actual owned RTL service and a modeled
512-bit memory backend. The fixture returns a nonzero corrupted payload and
fatal status at the EMIF boundary. It does not use the vendor ECC encoder or
inject a physical DDR codeword. The separately qualified vendor ECC model is
recorded in [ECC fault qualification](DDR_ECC_FAULT_QUALIFICATION.md).
The new example is not instantiated in the currently accepted card image.
No hardware load, physical injection, flash write or EEPROM write ran here.

## Response and application contract

- A read with the generated EMIF fatal status `0xf` returns zero payload and
  preserves the fatal status and physical-page attribution. Zero is invalid
  data in this case, not successful correction. Other status behavior stays
  unchanged. A caller must inspect status before using a response.
- The application consumes the failed operation response so the existing
  retirement barrier can drain it. It must not wait for retirement before
  accepting that response; doing so would deadlock the barrier.
- The application records physical page, allocation generation and error code
  in a held loss notification. The example's generation is local to its reset
  context; it is not a global session token or a replacement for a future ABI.
- Acknowledging the loss notification records an application decision. It
  does not prove that the map has committed retirement.
- The committed retirement notification and the application acknowledgement
  can arrive in either order. The example retains both and requires both
  before allocation of a replacement. A BAD_PAGE response itself establishes
  map rejection; a fatal read requires the matching retirement report.
- Replacement allocates a new page through the original client slot. It does
  not free, reuse or remap the retired page. The example does not silently
  redirect an old outstanding request to a different physical allocation.
- The replacement is explicitly initialized with a generation-specific test
  pattern. This rebuilds disposable demonstrator state. It does not recover
  old application contents or prove recovery from an unverified replica.
- Exhaustion stops the application with an explicit allocation failure.
  A data mismatch without fatal ECC stops with a corruption failure; the
  example does not assume every mismatch proves a defective memory cell.
- Interface-progress timeout or service failure stops new example requests.
  Failure is not a drain proof. Keep ownership of any uncertain outstanding
  operation and apply a separately defined containment/reset procedure.

## Implementation

`hardware/ddr3_bringup/rtl/ddr_page_recovery_demo.sv` is a finite, destructive
one-page example. Each successful pass writes and reads all64 512-bit words
of a4-KiB allocation. `VERIFY_PASSES` selects the number of verified passes
before DONE. Default values use20-bit physical pages and three verified passes.
Page width, pass count and progress timeout must be positive configuration
values. The example's generation refuses wrap instead of reusing a token.

Wire its allocation and request/response ports to one exclusive client of
`ddr_multi_client_memory_service`. Connect the fault manager's committed
`retired_valid/page` report to the application and preserve that report for
other health consumers. Do not replace the report with request acceptance.
Connect service failure to the example's failure input. The application owns
`loss_ready`; a host event consumer must not silently acknowledge data loss
on its behalf. The example intentionally pauses for that decision, while the
shared service remains available to unrelated clients.

Failure reasons are1 allocation exhaustion,2 data mismatch,3 unexpected access
error,4 service failure,5 progress timeout,6 generation exhaustion and7 invalid
state. The raw fatal/BAD_PAGE reason belongs to the separately held loss record.
All counters and ownership context reset together. This does not supply
allocation free, session persistence or safe mid-operation reset recovery.

## Executed verification

Run the standalone composition without hardware:

```sh
make ddr-page-recovery-sim
```

The same target runs in the ordinary host-only `make check` path.

| Fixture mode | Required result |
| --- | --- |
| Replacement | One fatal read, zero fatal payload, one acknowledged loss, one replacement and three full verified passes |
| Retirement report delayed | Acknowledgement alone does not permit allocation; the manager's held committed report releases recovery later |
| Application acknowledgement delayed | Committed retirement alone does not permit allocation; the loss identity remains stable |
| Retired-page probe | The original owner receives BAD_PAGE and zero without another memory command |
| Repeated losses and exhaustion | Three pages retire; two replacements occur; allocator exhaustion stops the application explicitly |
| Silent corruption | A mismatch without fatal ECC stops the application; no invented retirement or successful recovery |
| Unrelated allocation | Its exact control data remains readable during the paused loss and after completion/failure |

Both simulators pass all three fixture modes. Memory readiness varies, reads
are delayed and full-page contents are stored in the model. The existing
multi-client fixture also checks zero fatal payload while retaining error/page
attribution and retirement drain. Its response-backpressure coverage remains.
Negative regressions prove that the previous access guard fails the fatal
payload check and that bypassing the retirement gate fails the recovery check.

The first fixture sampled ready after the accepting edge and incorrectly
waited for a second acceptance. Its watchdog stopped before the application
started. The fixture now samples ready before the handshake edge. No service
or application workaround was added for that fixture error; the failed log
remains in local build history.

## Isolated exact-part resource fit

The current example also passes Quartus25.1 map and fit for
`5SGSMD5K1F40C1`, with zero physical pins,1,332 virtual pins,206 registers
and no block RAM. Its reported1,015 ALMs include667 ALMs containing virtual
pins, so this is not the cost of integrating the example into the board.
The virtual-port probe uses a nominal200-MHz clock; it does not supply board
I/O timing or complete timing signoff. No assembler or programmer runs.

An initial owned truncation warning on the word increment was corrected with
an explicit6-bit increment. The fresh current-source probe has only expected
map warnings for constant outputs and folded virtual assignments; fit has
zero warnings. The earlier logs remain local history, not the accepted
current-source probe. The known working SOF is unchanged.

## Remaining acceptance

| Capability | Current evidence | Still required |
| --- | --- | --- |
| Startup health | Physical full-capacity qualification and exclusion | Longer cross-start characterization and policy |
| Owned access | Physical diagnostic access and composed simulation | Production allocation identities and lifecycle |
| Runtime retirement | Existing service simulation plus application recovery composition | Controlled physical DBE, retained map/event and independent control-page proof |
| Corrected errors | Vendor72-bit codeword-model qualification | Hardware counters, thresholds and scrub policy |
| Replacement | Card-side example in simulation | Integration in the board image and physical trial |
| Allocation free | Absent from ABI07/current monotonic allocator | Drain, revocation, reuse and stale-reference rejection |
| Session identity | Local example generation only | Shared card/host context and reset semantics |
| Application data loss | Explicit held example notification | Versioned production event/ownership contract |

Do not use the raw global sticky ECC-injection CSR as an application feature.
A physical test needs a bounded owned-page mechanism, writer exclusion,
arm/disarm readback and uncertain-state containment before any live stimulus.
This memory work does not defer QSFP lifecycle, configuration health, cold boot,
settings, external management or the other [whole-card requirements](../LIMITATIONS.md).

## Preserved evidence

The checkpoint (internal record, not published) records
exact source hashes, the three paired fixture modes, expected negative
regressions, current-source virtual-pin fit, retained earlier failures and the
full portable run. The full run exits0 after519s in job
`fpga-mcp-job-wbkwuqbl`; its final recovery inputs match the current source.
No new main-image fit, SOF load or physical fault test is implied.
