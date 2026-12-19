# Milestone 2: Upstream & Community Porting Ecosystem Research

## Goal
Audit existing ZX279128S mainline Linux/OpenWrt ports, ZTE E1600/H3601 community attempts, and map driver/DTS compatibility gaps.

## Implementation Plan
1. Deep-dive Zlion-Y/e2631-mainline-zx279128s and Zlion-Y/zte-e2631-openwrt repositories (drivers, DTS, SPI-NAND, packaging, blockers).
2. Survey OpenWrt forums, GitHub, and hardware teardown/conversion reports for ZTE E1600, H3601/H3601P, and ZX279128S/R variants.
3. Map extracted E1600/H3601 DTB nodes and peripherals against E2631 mainline DTS and upstream OpenWrt drivers (mt76, Ethernet, SPI-NAND, PCIe, clocks/reset, GPIO).

## Todos
- [x] [explore] Audit Zlion-Y ZX279128S mainline kernel and OpenWrt repositories
- [x] [explore] Survey community attempts, teardowns, UART pinouts, and E1600-to-H3601 conversion methods
- [x] [build] Build subsystem-by-subsystem DTS and driver gap matrix (E1600/H3601 vs E2631/mainline)
