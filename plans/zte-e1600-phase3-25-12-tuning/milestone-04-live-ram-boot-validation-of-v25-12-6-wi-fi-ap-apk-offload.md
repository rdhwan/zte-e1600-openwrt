# Live RAM-Boot Validation of v25.12.6, Wi-Fi AP, apk & Offload

## Goal
RAM-boot the v25.12.6 + Linux 6.18.55 read-only initramfs on the live E1600 and validate LuCI, apk update/install, dual-band Wi-Fi 6 AP + throughput, ACP coherent DMA stability, and hardware NAT offload.

## Implementation Plan
1. Transfer and RAM-boot v25.12.6 initramfs uImage-ramboot via U-Boot (0 bytes written to flash).
2. Verify automatic Wi-Fi 6 AP bring-up (2.4 GHz + 5 GHz), LuCI UI, and apk update + installing a =m kmod package.
3. Stress-test wired Gigabit NAT + 5 GHz Wi-Fi throughput under ACP coherent DMA + PPE/FFE/IDM offload and verify 1 Gbps link on all 4 Ethernet ports.

## Todos
- [x] [build] RAM-boot v25.12.6 + 6.18.55 read-only initramfs on live E1600
- [x] [build] Verify LuCI, apk update (official 25.12.6 feeds), and installing a =m kmod package
- [x] [build] Validate Wi-Fi 6 AP, 1 Gbps Ethernet, and stability under ACP DMA + PPE/FFE/IDM offload
