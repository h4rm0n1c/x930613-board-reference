# DDR ECC fault qualification — 2026-10-19

**CONFIRMED offline:** the generated Quartus25.1 controller includes an ECC
injection path. Its CSR and actual72-bit encoder/decoder pass paired Icarus
and Verilator probes. No live JTAG write, memory injection or hardware
programming was performed. Physical retirement remains **UNVERIFIED**.

## What the current generated design establishes

The top-level Qsys input has `CTL_CSR_READ_ONLY=1`, but the synthesized CSR
instance reports both `CTL_CSR_READ_ONLY=0` and `CTL_ECC_CSR_READ_ONLY=0`.
These are different controls. Follow generated wiring and mapped parameters;
do not infer the resulting access policy from that top-level label.

The generated embedded JTAG master has its write output connected through
the CSR interconnect, c0 wrapper, next-generation controller and CSR block.
This is source/map evidence for the new combined candidate, not a physical
write test or proof that the restored ABI07 image has identical provenance.

The ECC control word's bit2 requests SBE injection and bit3 DBE injection.
Both are sticky until explicitly rewritten; they are not one-shot commands.
The encoder wrapper registers a mask of01 for SBE or11 for DBE, with DBE
priority if both controls are set, and XORs it into bits1:0 **after** encoding.
It applies across the configured ECC words and write/RMW paths while armed.
This corrupts codewords rather than merely spoofing an error-status pulse.

The existing read-only script uses JTAG byte address0x04c0 for the control
word: c0 base0x0400 plus local word0x30 times4. That address still requires
exact-image route/readback verification before any future write. The script
remains read-only and no generic CSR-write utility has been added.

## Executed tests

`build/ddr-ecc-csr-source-probe-lt4re59w/` contains these offline probes:

- The unchanged CSR is instantiated with mapped non-policy parameters and
  separate writable/read-only ECC variants while general CSRs are read-only.
  Both simulators confirm independent masks, sticky SBE/DBE across32 idle
  cycles, byte-enable behavior and explicit disarm preserving ECC/correction.
- The unchanged mapped72-bit encoder/decoder configuration runs21,032 cases
  per simulator: eight payloads, one clean codeword, all72 single-bit positions
  and all2,556 two-bit pairs. Single data-bit errors return corrected payload;
  check-bit-only errors preserve payload and assert `err_sbe` without
  `err_corrected`/`err_detected`. Every tested two-bit pair reports fatal DBE.
  Triple/higher-order corruption is outside this qualification.
- The wrapper source combines `err_sbe` with correction status for its SBE
  reporting, so check-bit-only errors are not discarded. These are logical
  codeword positions, not an established physical chip/DQ assignment.

The first fixture wrongly expected payload-correction flags for a check-bit
fault; its expectation was corrected after inspecting the vendor equations.
Verilator's default settling limit also rejects the generated vector XOR
chains; the unchanged source passes with `--converge-limit 1000`. Exact-file
diagnostic scopes cover three CSR width expansions and the two generated
XOR-netlist files' vector-recursion warnings. Owned fixture warnings stay
fatal. Both original failures and final passes are recorded.

## Next physical acceptance boundary

Qualify a finite operation on an allocator-owned disposable page, with all
other DDR writers and background correction/scrub activity accounted for.
Verify arming and completion, then explicitly disarm and read back the mode
before the fault-detection read. Observe SBE correction first; DBE retirement
must then retain its event/data-loss reason, reject reuse of that page and
leave a separately owned control page intact. Unknown disarm/drain state must
retain ownership and stop ordinary memory use; timeout is not cancellation.

The sticky global CSR route has no page-address filter and is not a reusable
production injection API. A future bounded wrapper needs exclusion, operation
identity, guarded arming/disarming and recovery. No such live routine is
claimed here. This work waits for image/transport qualification, not user input.
It does not validate physical DDR signaling, retained data or runtime scrubbing.

Preserved vendor originals, mapped parameters, probes and logs:
`<corpus>/docs/ddr-ecc-fault-path-20261019/`.
The32-file manifest SHA256 is
`4196e350e74088d09977f357d7bed65683ef7ece3fca6e128e4d4044a55a6e22`.
