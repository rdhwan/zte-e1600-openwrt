# SPI-NAND FS35ND01G (0xcd 0xea) Kernel Patch

## Goal
Confirm Foresee FS35ND01G-S1Y2QWFI100 (0xcd 0xea) datasheet/driver parameters and add a clean Linux 6.18 spinand patch for drivers/mtd/nand/spi/foresee.c.

## Implementation Plan
1. Confirm FS35ND01G (0xcd 0xea) ReadID method, 2 KiB/64 B/128 KiB geometry, OOB layout, and ECC status bits.
2. Author clean foresee.c kernel patch in target/linux/sanechips/patches-6.18/.
3. Verify patch applies cleanly via make target/linux/prepare.

## Todos
- [ ] [explore] Verify FS35ND01G (0xcd 0xea) ReadID, OOB layout, and ECC status bits
- [ ] [build] Author Linux 6.18 foresee.c kernel patch for FS35ND01G (0xcd 0xea)
- [ ] [build] Verify kernel patches apply cleanly with make target/linux/prepare
