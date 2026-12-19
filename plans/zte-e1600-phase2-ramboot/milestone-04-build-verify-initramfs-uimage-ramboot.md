# Build & Verify initramfs uImage-ramboot

## Goal
Build ONLY the non-destructive soft-float initramfs uImage-ramboot with kmod-mt7915e, nand-utils, dropbear, and openssh-sftp-server, and verify 0x48008000 load/entry addresses.

## Implementation Plan
1. Configure .config for zte_zxhn-e1600 initramfs-only with required packages and soft-float cortex-a9.
2. Compile toolchain, Linux 6.18 kernel, and initramfs uImage-ramboot.
3. Verify mkimage -l reports Load/Entry 0x48008000 and readelf confirms soft-float ABI.

## Todos
- [ ] [build] Configure .config for zte_zxhn-e1600 initramfs with mt7915e, nand-utils, and SSH/SFTP
- [ ] [build] Build initramfs uImage-ramboot
- [ ] [build] Verify mkimage -l (0x48008000 load/entry) and soft-float ELF ABI
