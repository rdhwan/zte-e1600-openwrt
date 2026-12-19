# Phase 2 Polish & v25.12.6 + Linux 6.18.55 Compatibility Audit

## Goal
Apply omg-oracle Phase 2 polish fixes, add openwrt v25.12.6 as a separate shallow submodule (keeping upstream/openwrt untouched), and validate porting generic/*-6.18 + sanechips + mt76 L2C patch onto v25.12.6.

## Implementation Plan
1. Apply oracle polish: fs35nd01g_ecc_get_status return strength/2 (2), 11-mt76-caldata error-path unmount, verify-ramboot.sh direct FDT/L2C checks, refresh README.md and phase2-validation-report.md.
2. Add openwrt/openwrt tag v25.12.6 as shallow submodule upstream/openwrt-25.12 (keep upstream/openwrt untouched as rollback).
3. Prototype bridging target/linux/generic/*-6.18, target/linux/sanechips, and mt76 L2C patch onto v25.12.6; verify make target/linux/prepare and check mac80211/mt76/kmod compatibility.

## Todos
- [x] [build] Apply omg-oracle Phase 2 polish (FS35ND01G ECC threshold, 11-mt76-caldata, verify-ramboot, docs)
- [x] [build] Add openwrt/openwrt v25.12.6 shallow submodule at upstream/openwrt-25.12
- [x] [build] Audit and dry-run Linux 6.18.55 + sanechips + mt76/mac80211 + kmod bridge on v25.12.6
