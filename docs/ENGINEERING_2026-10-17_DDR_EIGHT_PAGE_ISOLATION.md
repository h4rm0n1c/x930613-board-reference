# 2026-10-17 eight-page DDR isolation trial

**Result: CONFIRMED within the recorded bounded scope.** On the live ABI 0.7 image, the supervised host workflow started from acknowledged allocation result ID 15 and allocated pages 16–23 in one VFIO session. It wrote a distinct 4-KiB `xorshift32` payload to each page using base seed `0x13579bdf`, completing all eight writes before rereading any page. The deferred reread of all eight pages passed, including host source/destination boundaries and guard checks. All 120 DMA chunks returned status `0x00000011`.

Allocation result ID 23 acknowledged page 23. The post-run capture reports two bad pages, 1,048,574 usable pages, no DDR DMA error, and the DDR window restored to page 1. The PCI command returned to `0x0000`, BAR0/BAR2 to `0xfa008000`/`0xfa000000`, the endpoint remained unbound with null driver override, and the root port's original `auto` power policy was restored. The FPGA was not programmed or reset.

Exact command:

```sh
make platform-ddr-repeat-check ARGS="--allow-ddr-roundtrip --previous-result-id 15 --page-isolation-pages 8 --length 4096 --pattern xorshift32 --seed 0x13579bdf --log-dir <archive>"
```

The helper source SHA256 is `d45903aeefb933514adaf46d86fbf419e564119ee44e514469144c2fdb8285c7`; helper binary SHA256 is `9dcbcd9ca38e1e3c534124d1f1a82159b10dbc10939733939da41ad9b6f81235`; runner SHA256 is `7737cb9f06ba8b6a7ebbb192c291ecd0f3913fe0962810197a7d4850e6003cf4`. The live ABI does not expose a bitstream hash; the saved SOF is prior reviewed-load provenance only.

This proves page isolation only for pages 16–23 with the recorded bounded payload. It is not broad address coverage, a full-map alias test, throughput qualification, ECC fault testing, production DMA, or PCIe recovery. ABI 0.7 has no page-free command, so pages 2–23 remain allocated until FPGA reset; no reset was performed.

The complete run and hash manifest are in `<archive>`. See the machine-readable [checkpoint](checkpoints/2026-10-17-ddr-eight-page-isolation.json).
