# Milestone 1: Deep Firmware & Device Tree Extraction

## Goal
Extract and decompile embedded DTBs/FDTs, U-Boot metadata, MTD partitions, ZTE upgrade headers, and kernel/rootfs driver clues from materials/1. E1600 convert to H3601/.

## Implementation Plan
1. Extract and decompile FDT/DTBs from mtd1.bin, upgrade.bin, and upgrade-brazil.bin into docs/findings/dts/ and diff them.
2. Inspect mtd1.bin U-Boot environment, bootargs, mtdparts, unlock/TFTP/upgrade flow, and memory map.
3. Dissect upgrade.bin and upgrade-brazil.bin headers, checksum/signature checks, uImage kernel, and rootfs/modules (Wi-Fi, Ethernet/switch, SPI-NAND, PCIe).
4. Analyze mtd2.bin-mtd5.bin (including JFFS2 in mtd4.bin) for calibration/NVRAM/config layout and safe backup/entry-point flow.

## Todos
- [x] [build] Extract and decompile DTBs from mtd1.bin, upgrade.bin, and upgrade-brazil.bin
- [x] [build] Analyze mtd1.bin U-Boot environment, mtdparts, bootargs, and flashing commands
- [x] [build] Dissect upgrade.bin and upgrade-brazil.bin headers, kernel, and rootfs/driver modules
- [x] [build] Inspect mtd2.bin-mtd5.bin for JFFS2/NVRAM/EEPROM/calibration layout
