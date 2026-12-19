# ZTE E1600 Phase 3: OpenWrt v25.12.6 + Linux 6.18.55, Curated kmods & HW Offload

Topic slug: `zte-e1600-phase3-25-12-tuning`

## Milestones
- [Phase 2 Polish & v25.12.6 + Linux 6.18.55 Compatibility Audit](./milestone-01-phase-2-polish-v25-12-6-linux-6-18-55-compatibility-audit.md) — Apply omg-oracle Phase 2 polish fixes, add openwrt v25.12.6 as a separate shallow submodule (keeping upstream/openwrt untouched), and validate porting generic/*-6.18 + sanechips + mt76 L2C patch onto v25.12.6.
- [Build v25.12.6 Read-Only initramfs, apk Feeds & Curated kmods](./milestone-02-build-v25-12-6-read-only-initramfs-apk-feeds-curated-kmods.md) — Build a verified read-only v25.12.6 + Linux 6.18.55 initramfs uImage-ramboot with LuCI, clean /etc/apk/repositories.d/ config, 11 baked-in (=y) kmods, and 23 installable (=m) kmods in target apk packages.
- [Integrate E2631 HW Offload (FFE/IDM/PPE) & ACP Coherent DMA](./milestone-03-integrate-e2631-hw-offload-ffe-idm-ppe-acp-coherent-dma.md) — Integrate Zlion-Y/zte-e2631-openwrt FFE/IDM/PPE hardware flow offload and ACP coherent DMA (acp@a20000 + dma-coherent) onto the E1600 DTS/kernel, check GEPHY 1 Gbps negotiation, and rebuild verified read-only initramfs.
- [Live RAM-Boot Validation of v25.12.6, Wi-Fi AP, apk & Offload](./milestone-04-live-ram-boot-validation-of-v25-12-6-wi-fi-ap-apk-offload.md) — RAM-boot the v25.12.6 + Linux 6.18.55 read-only initramfs on the live E1600 and validate LuCI, apk update/install, dual-band Wi-Fi 6 AP + throughput, ACP coherent DMA stability, and hardware NAT offload.
- [Phase 3 Report & Phase 4 Non-Destructive Dual-Slot Blueprint](./milestone-05-phase-3-report-phase-4-non-destructive-dual-slot-blueprint.md) — Document Phase 3 live benchmark/validation results, finalize the upstream submodule cleanup once v25.12.6 is proven, and design the Phase 4 non-destructive slot1 (0x02300000) persistent install plan.
