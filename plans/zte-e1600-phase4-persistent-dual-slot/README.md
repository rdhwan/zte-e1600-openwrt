# ZTE E1600 Phase 4: Persistent Dual-Slot, sysupgrade & Stock Web UI Upgrade

Topic slug: `zte-e1600-phase4-persistent-dual-slot`

## Milestones
- [Audit Stock CTCC cspd Web UI & Port Dual-Slot Kernel/Tuning Stack](./milestone-01-audit-stock-ctcc-cspd-web-ui-port-dual-slot-kernel-tuning-stack.md) — Extract and audit stock CTCC cspd/web-upgrade verification from backups/mtd5_slot0.bin JFFS2, port E2631 dual-slot kernel patches (029/030/033/039) with E1600 bad-block awareness, and add persistent DTS + netune/sysctl tuning.
- [Build & Verify Persistent factory.bin, sysupgrade & e1600-fwslot Tooling](./milestone-02-build-verify-persistent-factory-bin-sysupgrade-e1600-fwslot-tooling.md) — Port mkfactory.mjs, e1600-fwslot, lib/upgrade/platform.sh, and trial/commit rollback; build and offline-verify v25.12.6 persistent factory/sysupgrade (0x40008000) and updated initramfs images.
- [Live Non-Destructive Install to slot1 (0x02300000) & 256 MiB Validation](./milestone-03-live-non-destructive-install-to-slot1-0x02300000-256-mib-validation.md) — Install OpenWrt into slot1 (serial=0x5) via RAM-boot leaving stock slot0 (serial=0x4) untouched, verify cold boot with full 256 MiB RAM, persistent overlay, Gigabit + netune, Wi-Fi 6 + IDM, and rollback to stock slot0.
- [Live sysupgrade (CLI/LuCI) & Stock CTCC Web UI Upgrade Validation](./milestone-04-live-sysupgrade-cli-luci-stock-ctcc-web-ui-upgrade-validation.md) — Validate OpenWrt CLI/LuCI sysupgrade with config preservation and trial/commit rollback, plus test direct Stock CTCC Web UI factory.bin upgrade if confirmed safe by M1 cspd audit.
- [Phase 4 Release Docs, User Guide & Final Oracle Audit](./milestone-05-phase-4-release-docs-user-guide-final-oracle-audit.md) — Document Phase 4 live persistent/sysupgrade/WebUI results, write end-user flashing & recovery README guide, and pass final omg-oracle verification.
