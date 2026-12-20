# 2026-10-17 bounded sustained DDR integrity trial

**Result: CONFIRMED within the recorded bounded scope.** On the live ABI 0.7 image, the supervised host workflow allocated page 15 after acknowledged result ID 14. The helper performed 128 full-page write/read/compare iterations, each with a distinct deterministic xorshift32 pattern derived from base seed `0x12345678`, then reread and compared the final page contents once more. All 1,285 DMA chunks returned status `0x00000011`; guards, source/destination boundaries, DMA shutdown, mapping release, and cleanup passed.

The run wrote 128 × 4,096 = 524,288 payload bytes and read 129 × 4,096 = 528,384 bytes including the final reread. Allocation result ID 15 acknowledged page 15. The post-run ABI capture reports two bad pages, 1,048,574 usable pages, no DDR DMA error, and the DDR window back at page 1. The endpoint remained unbound, PCI command was `0x0000`, BAR0/BAR2 were restored to `0xfa008000`/`0xfa000000`, driver override was null, and the root port's original `auto` PM policy was restored.

The exact command was:

```sh
make platform-ddr-repeat-check ARGS="--allow-ddr-roundtrip --previous-result-id 14 --sustained-iterations 128 --length 4096 --pattern xorshift32 --seed 0x12345678 --log-dir <archive>"
```

The helper source SHA256 is `d45903aeefb933514adaf46d86fbf419e564119ee44e514469144c2fdb8285c7`; helper binary SHA256 is `9dcbcd9ca38e1e3c534124d1f1a82159b10dbc10939733939da41ad9b6f81235`; runner SHA256 is `7737cb9f06ba8b6a7ebbb192c291ecd0f3913fe0962810197a7d4850e6003cf4`. The run did not program or reset the FPGA. The saved SOF identity remains historical reviewed-load provenance; the live ABI does not expose a bitstream hash.

This is one bounded repeated-integrity test on one allocated 4-KiB page. It does not establish DDR address coverage, alias resistance across the full map, error correction/retirement behavior, throughput, longer-duration reliability, production DMA, or PCIe fault recovery. ABI 0.7 has no page-free command, so pages 2–15 remain allocated until FPGA reset. No reset was performed.

Artifacts and SHA256 manifest are in `<archive>`; the machine-readable project checkpoint is [`checkpoints/2026-10-17-ddr-sustained.json`](checkpoints/2026-10-17-ddr-sustained.json).
