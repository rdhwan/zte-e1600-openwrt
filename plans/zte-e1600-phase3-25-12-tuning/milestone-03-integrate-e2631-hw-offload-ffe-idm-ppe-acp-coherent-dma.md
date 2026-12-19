# Integrate E2631 HW Offload (FFE/IDM/PPE) & ACP Coherent DMA

## Goal
Integrate Zlion-Y/zte-e2631-openwrt FFE/IDM/PPE hardware flow offload and ACP coherent DMA (acp@a20000 + dma-coherent) onto the E1600 DTS/kernel, check GEPHY 1 Gbps negotiation, and rebuild verified read-only initramfs.

## Implementation Plan
1. Audit acp@a20000 kernel init, FFE (034), IDM (035), and GEPHY autoneg/swing on E1600.
2. Wire acp@a20000, dma-coherent (pcie0/pcie1/idm), and FFE/IDM/PPE into zx279128s-zte-zxhn-e1600.dts while keeping all 8 MTD partitions strictly read-only.
3. Rebuild v25.12.6 initramfs uImage-ramboot and pass scripts/verify-ramboot.sh.

## Todos
- [ ] [explore] Audit acp@a20000 init, FFE (034), IDM (035), and GEPHY 1 Gbps negotiation
- [ ] [build] Enable FFE/IDM/PPE offload and ACP coherent DMA in E1600 DTS and overlay
- [ ] [build] Rebuild and verify offload-enabled read-only v25.12.6 initramfs uImage-ramboot
