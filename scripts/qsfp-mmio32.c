/* Ordered, full-width lab MMIO for the reset-held QSFP snapshot only.
 * The caller owns admission, mapping lifetime and exclusive device access.
 * No file, PCI command, DMA, reset or PHY-write access exists here.
 */
#include <stdint.h>
#include <stddef.h>
#if __BYTE_ORDER__ != __ORDER_LITTLE_ENDIAN__
#error "This reviewed MMIO transport requires a little-endian host"
#endif
int catapult_qsfp_read32(void *mapping, uint32_t offset, uint32_t *value)
{
    if (!mapping || !value || offset >= 4096 || offset % 4 ||
        (uintptr_t)mapping % _Alignof(uint32_t))
        return -1;
    __sync_synchronize();
    *value = ((volatile uint32_t *)mapping)[offset / 4];
    __sync_synchronize();
    return 0;
}
int catapult_qsfp_snap(void *mapping, uint32_t offset, uint32_t value)
{
    if (!mapping || (uintptr_t)mapping % _Alignof(uint32_t) ||
        (offset != 0x500 && offset != 0x540) || value != 0x534e4150)
        return -1;
    __sync_synchronize();
    ((volatile uint32_t *)mapping)[offset / 4] = value;
    __sync_synchronize();
    return 0;
}
