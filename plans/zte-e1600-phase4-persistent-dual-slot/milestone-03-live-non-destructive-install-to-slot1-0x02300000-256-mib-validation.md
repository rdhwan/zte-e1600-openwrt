# Live Non-Destructive Install to slot1 (0x02300000) & 256 MiB Validation

## Goal
Install OpenWrt into slot1 (serial=0x5) via RAM-boot leaving stock slot0 (serial=0x4) untouched, verify cold boot with full 256 MiB RAM, persistent overlay, Gigabit + netune, Wi-Fi 6 + IDM, and rollback to stock slot0.

## Implementation Plan
1. RAM-boot updated initramfs and flash OpenWrt into slot1 (0x02300000, serial=0x5) via e1600-fwslot leaving stock slot0 untouched.
2. Cold-boot from SPI-NAND and verify full 256 MiB RAM, persistent JFFS2 overlay across reboots, apk persistence, netune/1G Ethernet, Wi-Fi 6 + PPE/IDM offload, and zero OOM under high-speed iperf3.
3. Verify 1-command rollback to stock slot0 (e1600-fwslot switch) and return to OpenWrt slot1.

## Todos
- [ ] [build] Flash OpenWrt into slot1 (serial=0x5) from RAM-boot leaving stock slot0 intact
- [ ] [build] Verify cold boot, full 256 MiB RAM, persistent overlay, netune/1G, and Wi-Fi/IDM stability
- [ ] [build] Verify instant rollback to stock slot0 and return to OpenWrt slot1
