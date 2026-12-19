# ZTE E1600 Phase 2: Read-Only OpenWrt initramfs Bring-Up & Backup

Topic slug: `zte-e1600-phase2-ramboot`

## Milestones
- [Host Readiness & OpenWrt sanechips Tree Setup](./milestone-01-host-readiness-openwrt-sanechips-tree-setup.md) — Install missing Arch Linux build prerequisites, clone Zlion-Y/openwrt-sanechips-mirror (pr-zte-zxhn-h3600) and Zlion-Y/zte-e2631-openwrt, pass make prereq, and audit E2631 overlay compatibility.
- [SPI-NAND FS35ND01G (0xcd 0xea) Kernel Patch](./milestone-02-spi-nand-fs35nd01g-0xcd-0xea-kernel-patch.md) — Confirm Foresee FS35ND01G-S1Y2QWFI100 (0xcd 0xea) datasheet/driver parameters and add a clean Linux 6.18 spinand patch for drivers/mtd/nand/spi/foresee.c.
- [Read-Only zte_zxhn-e1600 Board Support (DTS & Target)](./milestone-03-read-only-zte-zxhn-e1600-board-support-dts-target.md) — Author zx279128s-zte-zxhn-e1600.dts and board target/base-files entries with ALL SPI-NAND partitions read-only, soft-float cortex-a9, L2C lock, USB disabled, dual-PCIe MT7915, 4x internal GEPHYs, and verified LEDs/buttons.
- [Build & Verify initramfs uImage-ramboot](./milestone-04-build-verify-initramfs-uimage-ramboot.md) — Build ONLY the non-destructive soft-float initramfs uImage-ramboot with kmod-mt7915e, nand-utils, dropbear, and openssh-sftp-server, and verify 0x48008000 load/entry addresses.
- [RAM-Boot, Full Flash Backup & Hardware Validation](./milestone-05-ram-boot-full-flash-backup-hardware-validation.md) — Transfer uImage-ramboot to Windows TFTP host (192.168.1.100), RAM-boot via U-Boot, capture SHA-256-verified off-device nanddump backups of all flash partitions, and validate all peripherals.
