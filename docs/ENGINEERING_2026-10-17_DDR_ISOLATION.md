# Three-page DDR isolation trial — 2026-10-17

This live test closes the first multi-page DDR isolation result on the already
loaded ABI 0.7 lab image. It does not establish sustained integrity, a full
address-line test, live bad-page retirement, production DMA or QSFP function.
No FPGA image was loaded and no configuration-flash or EEPROM write occurred.

## Trial and result

The supervised runner verified the current ABI 0.7 allocation result ID 11,
ready/degraded DDR service, two reported bad pages, idle DMA/window, isolated
VFIO group and the known endpoint topology before binding. It then consumed
three consecutive client-1 allocation results and confirmed the physical pages
were distinct:

| Request/result ID | Allocated physical page | Result |
| --- | --- | --- |
| 12 | 12 | acknowledged, healthy-page map probe passed |
| 13 | 13 | acknowledged, healthy-page map probe passed |
| 14 | 14 | acknowledged, healthy-page map probe passed |

Each page received a full 4096-byte `xorshift32` payload using base seed
`0x12345678` and a different per-page seed. The helper immediately checked
each write/readback, completed all three writes, and then revisited all three
pages for deferred readback. This ordering tests that selecting and writing a
later page does not overwrite an earlier page. The complete child log records
45 bounded DMA chunks: five chunks per 4-KiB transfer, for each page's
host-to-DDR write, immediate DDR-to-host check and deferred reread. Every
chunk returned status `0x11` (DONE and length reached); all data, boundary and
host guard checks passed. The helper reset DMA, proved BME-off/DMA-idle/
Transactions-Pending-clear, released IOMMU mappings and emitted both success
markers.

The post-run snapshot shows result ID 14/page 14, DDR ready with the same two
bad pages and no DMA error. The active DDR window returned to the original
page 1. Host cleanup restored PCI command `0x0000`, BAR words
`0xfa008000/0xfa000000`, the unbound endpoint and null override; the root
runtime-PM policy returned to `auto`. A post-run sysfs/config read confirmed
those host settings. The exact before/after captures and child log are in
`<archive>`.

The successful helper SHA256 is
`bd6a8de47d99ac9f59a39a37ebcd66e902557693931ee50a95eb789f3d5e3a78`;
its C source SHA256 is
`8a75c1702d6f8e461e0cab3df4f6be9b559880de9ff12bc5ab81b3c30bf8025e`, and
the supervised runner SHA256 is
`8991f932570a528ce7c69ea6cde7fdfd640362b00dd240923518eb5d9d97349a`.
The loaded image's live bitstream hash is not readable through this ABI; the
hardware report identifies it by the unchanged ABI/image identity and the
same-session allocation record. The earlier reviewed ABI 0.7 SOF hash remains
historical build provenance, not a live readback.

Three additional DDR pages remain allocated until FPGA reset; ABI 0.7 has no
free command. The result confirms isolation for pages 12–14 under this
bounded pattern/length, not isolation across the entire DDR array. Next data
service work is sustained integrity plus a separately reviewed controlled
unowned/invalid/retired-page rejection and recovery test.
