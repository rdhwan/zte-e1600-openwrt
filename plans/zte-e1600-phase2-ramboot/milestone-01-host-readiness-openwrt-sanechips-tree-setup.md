# Host Readiness & OpenWrt sanechips Tree Setup

## Goal
Install missing Arch Linux build prerequisites, clone Zlion-Y/openwrt-sanechips-mirror (pr-zte-zxhn-h3600) and Zlion-Y/zte-e2631-openwrt, pass make prereq, and audit E2631 overlay compatibility.

## Implementation Plan
1. Verify Arch Linux packages (swig, time, uboot-tools, ccache) and OpenWrt make prereq.
2. Clone openwrt-sanechips-mirror (pr-zte-zxhn-h3600) and zte-e2631-openwrt into build/.
3. Audit E2631 overlay patches (029-040), DTS, image/Makefile, and base-files for E1600 integration.

## Todos
- [ ] [build] Verify Arch Linux build dependencies and pass OpenWrt make prereq
- [ ] [build] Clone openwrt-sanechips-mirror (pr-zte-zxhn-h3600) and zte-e2631-openwrt
- [ ] [build] Audit E2631 overlay patches, DTS, and base-files for E1600 integration
