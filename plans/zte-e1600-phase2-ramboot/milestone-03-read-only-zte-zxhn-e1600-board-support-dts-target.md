# Read-Only zte_zxhn-e1600 Board Support (DTS & Target)

## Goal
Author zx279128s-zte-zxhn-e1600.dts and board target/base-files entries with ALL SPI-NAND partitions read-only, soft-float cortex-a9, L2C lock, USB disabled, dual-PCIe MT7915, 4x internal GEPHYs, and verified LEDs/buttons.

## Implementation Plan
1. Author zx279128s-zte-zxhn-e1600.dts with every SPI-NAND partition strictly read-only, macaddr@1e, 4x GEPHY, dual-PCIe, USB disabled, LEDs, and polled buttons.
2. Add zte_zxhn-e1600 device recipe (initramfs uImage-ramboot) and base-files network/Wi-Fi hotplug entries.
3. Compile DTB and audit decompiled output for read-only partitions, disabled USB, and L2C serialization.

## Todos
- [x] [build] Author zx279128s-zte-zxhn-e1600.dts with 100% read-only MTD partitions
- [x] [build] Register zte_zxhn-e1600 in image/Makefile and base-files
- [x] [build] Compile and audit DTB safety invariants (read-only flash, USB disabled, L2C lock)
