# RAM-Boot, Full Flash Backup & Hardware Validation

## Goal
Transfer uImage-ramboot to Windows TFTP host (192.168.1.100), RAM-boot via U-Boot, capture SHA-256-verified off-device nanddump backups of all flash partitions, and validate all peripherals.

## Implementation Plan
1. Transfer uImage-ramboot to Windows PC (192.168.1.100) and RAM-boot via tftp 0x42000000 + bootm 0x42000000.
2. Capture and checksum off-device nanddump backups of Bootloader, tag, wifi, usercfg, defcfg, slot0, slot1, and remaining flash over Gigabit Ethernet.
3. Validate SPI-NAND, physical Ethernet jack order (lan1..lan3/wan), dual-PCIe MT7915DAN Wi-Fi + eFuse, LEDs, and Reset/WPS buttons.

## Todos
- [x] [build] Transfer uImage-ramboot to Windows TFTP host and RAM-boot via U-Boot
- [x] [build] Capture and verify off-device nanddump backups of all original flash partitions
- [x] [build] Validate SPI-NAND, Ethernet jack mapping, dual-PCIe Wi-Fi, LEDs, and buttons
