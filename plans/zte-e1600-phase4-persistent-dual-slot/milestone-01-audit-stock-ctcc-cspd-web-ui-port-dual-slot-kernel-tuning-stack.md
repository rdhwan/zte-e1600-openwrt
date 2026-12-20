# Audit Stock CTCC cspd Web UI & Port Dual-Slot Kernel/Tuning Stack

## Goal
Extract and audit stock CTCC cspd/web-upgrade verification from backups/mtd5_slot0.bin JFFS2, port E2631 dual-slot kernel patches (029/030/033/039) with E1600 bad-block awareness, and add persistent DTS + netune/sysctl tuning.

## Implementation Plan
1. Extract stock CTCC cspd/upgrade binaries from plaintext JFFS2 in backups/mtd5_slot0.bin and audit exact Web UI upload checks.
2. Port E2631 patches 029/030 (in-data JFFS2 cleanmarkers), 033 (zx279128s-slotpart with E1600 bad-block-aware verhdr scan), and 039 (preserve BB markers) into scripts/apply-overlay-25.12.sh.
3. Add persistent E1600 DTS (keeping Bootloader/tag/wifi/usercfg/defcfg strictly read-only), CONFIG_CMDLINE_FORCE, e1600-netune (IRQ/RPS/XPS + ethtool PAUSE-off), and sysctl defaults (vm.min_free_kbytes=4096, netdev_max_backlog=4096).

## Todos
- [x] [explore] Extract and audit stock CTCC cspd Web UI upgrade checks from backups/mtd5_slot0.bin
- [x] [build] Port E2631 dual-slot kernel patches (029/030/033/039) with E1600 bad-block handling
- [x] [build] Add persistent E1600 DTS (RO Bootloader/tag/wifi) and e1600-netune/sysctl defaults
