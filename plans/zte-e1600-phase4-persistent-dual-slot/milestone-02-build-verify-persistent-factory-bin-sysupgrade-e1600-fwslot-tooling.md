# Build & Verify Persistent factory.bin, sysupgrade & e1600-fwslot Tooling

## Goal
Port mkfactory.mjs, e1600-fwslot, lib/upgrade/platform.sh, and trial/commit rollback; build and offline-verify v25.12.6 persistent factory/sysupgrade (0x40008000) and updated initramfs images.

## Implementation Plan
1. Port mkfactory.mjs (E1600 verhdr template key1=0x241, key2=0x1, product='ZXHN ZE1600 V1.0.0'), e1600-fwslot (stock prefix V1.0.1., bad-block-aware verhdr), lib/upgrade/platform.sh (CLI/LuCI sysupgrade), and e1600-trial/commit.
2. Build persistent factory/sysupgrade image (0x40008000 load/entry, 256 MiB RAM, SquashFS + JFFS2 overlay) and updated initramfs image.
3. Run scripts/verify-phase4-images.sh confirming load=0x40008000, CRCs, SquashFS/bad-block bounds, RO Bootloader/tag/wifi, ACP invariant, and soft-float ABI.

## Todos
- [x] [build] Port mkfactory.mjs, e1600-fwslot, lib/upgrade/platform.sh, and trial/commit rollback
- [x] [build] Build Phase 4 v25.12.6 persistent factory/sysupgrade and updated initramfs images
- [x] [build] Author and pass scripts/verify-phase4-images.sh offline safety and CRC checks
