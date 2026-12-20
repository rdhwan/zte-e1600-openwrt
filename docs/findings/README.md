# ZTE ZXHN E1600 — OpenWrt Porting Feasibility Study

> **Feasibility Verdict: HIGHLY FEASIBLE**
>
> Porting OpenWrt to the **ZTE ZXHN E1600** (converting to / sharing silicon with **ZXHN H3601**) does **not** require greenfield SoC reverse-engineering. Core bring-up for the **ZTE / Sanechips `ZX279128S`** SoC—including SMP, clock/reset/pinmux, modified PL011 UART, SPI-NAND (`spifc`), Ethernet switch/GMAC (`switchdev` + `phylink`), PCIe, and PL310 L2 cache deadlock mitigations—is already implemented on **Linux 6.18** in [`openwrt/openwrt` PR #25469](https://github.com/openwrt/openwrt/pull/25469) (`target/linux/sanechips`) and extended by [`Zlion-Y/zte-e2631-openwrt`](https://github.com/Zlion-Y/zte-e2631-openwrt).
>
> Remaining work for the E1600 is primarily **on-device hardware verification**, **board-specific DTS authoring** (MTD slot layout, 4-port Ethernet/PHY mapping, Wi-Fi PCI ID & caldata check, GPIO LEDs/buttons), and **non-destructive TFTP RAM-boot validation** before persistent flashing.

---

## Quick-Reference Hardware & Software Summary

| Attribute | ZTE E1600 (`71999E1600V9_200500`) Live Finding | Evidence Status |
|---|---|---|
| **SoC** | `ZXIC ZX279128R` silkscreen → `ZX279128S@A9,1000MHZ` (dual-core ARMv7 Cortex-A9, `414fc091`) | **Verified (Live Hardware & UART)** |
| **ABI / FPU** | **Soft-float ARMv7** (`# CONFIG_VFP is not set`; no VFP, no NEON, no hardware division) | **Verified (Local Firmware & Upstream Code)** |
| **RAM** | **256 MiB** (`ZENTEL A3T2GF40CBF` 2 Gbit DDR3/DDR3L; `0x40000000`, `0x10000000`) | **Verified (Live Hardware & UART)** |
| **Flash** | **128 MiB SPI-NAND** (`FORESEE FS35ND01G-S1Y2QWFI100`, WSON-8, **JEDEC `0xcd 0xea`**, 2 KiB page / 64 B OOB / 128 KiB erase, **4-bit on-die ECC per 512 B**; 7 marked bad blocks at multiples of block 113) | **Verified (Live Hardware & OpenWrt)** |
| **Dual-Slot MTD** | **28 MiB dual-slot**: `slot0` @ `0x00700000` (hdr `0x01fc0000`), `slot1` @ **`0x02300000`** (hdr `0x03bc0000`) — matches E2631 | **Verified (Live Hardware & UART)** |
| **Wi-Fi** | **`MEDIATEK MT7915DAN` + `MT7975DN`** (AX1800 2×2 DBDC, **dual-PCIe**: `14c3:7915` on `pcie0` + `14c3:7916` on `pcie1`; factory `caldata` in `mtd2`/`wifi` JFFS2 extracted via `11-mt76-caldata`) | **Verified (Live Hardware & OpenWrt)** |
| **Ethernet** | **4× GbE** (3 white LAN + 1 grey WAN), **4× internal GEPHYs** @ MDIO `0x0A`–`0x0D` (`OUI 0x212E54`), `PHY 0x0C` = `mac 2`, `sw_wan_port = 3`; factory MAC0 `a8:02:db:a3:a3:84` @ `tag` (OpenWrt `mtd1` / stock `mtd2`) offset **`0x1e`** | **Verified (Live Hardware & OpenWrt)** |
| **LEDs & Buttons** | 1 dual-color active-low LED (`VD2`): `GPIO 50` (`&gpio3 2`) Red, `GPIO 8` (`&gpio0 8`) Green (both ON = Yellow); active-low buttons: `GPIO 20` (`&gpio1 4`) Reset (top), `GPIO 18` (`&gpio1 2`) WPS/Mesh (bottom) | **Verified (Live Hardware & U-Boot `gpiotest`)** |
| **USB** | **Unpopulated** (`X3` footprint empty; keep USB `status = "disabled"`) | **Verified (Live PCB Inspection)** |
| **Bootloader** | Stock E1600 **U-Boot `2013.04`** (Dec 31 2020, interrupt `1`, password `5cE080@fyBD`) — has `tftp`, `bootm`, `bootz`, `nand`, `cspnand`, `md`, `mii`, `gpiotest`, `ping`; TFTP verified (`192.168.1.100` → `0x42000000`). **Keep `Bootloader` (OpenWrt `mtd0` / stock `mtd1`) untouched!** | **Verified (Live Hardware & UART)** |
| **Stock Kernel / DTB** | Linux `4.1.25` (`CONFIG_ARM_APPENDED_DTB=y`), 6,534 B DTB (`zte,zx279128-smp`) | **Verified (Local Firmware & Live UART)** |
| **OpenWrt Target** | `target/linux/sanechips` (Linux 6.18, PR #25469 + `zte-e2631-openwrt`) | **Verified (Upstream/Community Code)** |

---

## Top Technical Gotchas

1. **Mandatory Soft-Float Userspace (`arm_cortex-a9` without VFP/NEON)**:
   - Both the local `vmlinux-vn2.bin` (`# CONFIG_VFP is not set`) and live `ZX279128S` silicon testing (`Features: half thumb fastmult edsp thumbee tls`) confirm **no VFP, no NEON, and no hardware division**. OpenWrt `CPU_TYPE:=cortex-a9` (soft-float) is mandatory; hard-float (`vfpv3`/`neon`) binaries will crash with `SIGILL`.
2. **PL310 L2C-310 Cache I/O Read Deadlock**:
   - Under SMP + PCIe Wi-Fi load, concurrent PCIe MMIO reads and PL310 cache maintenance deadlock the bus. Upstream PR #25469 solves this via `zte,l2c-io-read-lock;` in DTS plus kernel/mt76 serialization patches (`005-ARM-l2c-Serialize-device-reads-with-cache-maintenanc.patch` and `001-wifi-mt76-serialize-register-reads-with-outer-cache.patch`).
3. **TFTP RAM-Boot MUST Load at `0x48008000` (Not `0x40008000`)**:
   - Although the stock `uImage` header specifies `0x40008000`, U-Boot places active Ethernet DMA ring buffers at `0x41000000` / `0x41800000`. Booting a TFTP-loaded `uImage` at `0x40008000` causes lockups; PR #25469's `Build/uImage-ramboot` uses **`0x48008000`**.
4. **ZTE-Modified PL011 UART & Forced Cmdline**:
   - `serial0@94404000` requires the `001-amba-serial-amba-pl011-Bring-back-zx29-UART-support.patch` (`arm,primecell-periphid = <0x0018c011>`), and `config-6.18` forces `CONFIG_CMDLINE="console=ttyAMA0,115200n8"` (`CONFIG_CMDLINE_FORCE=y`) to override U-Boot's stock `root=/dev/mtdblock8` ATAGs.
5. **USB Disabled on USB-less Boards**:
   - The SoC silicon and vendor DTB expose `usb@09000000` (`dwc2`) and `usb@09100000` (`dwc3`). Because the E1600 has no external USB port, leave USB `status = "disabled"` (as on E2631/Z500) to avoid probing unpopulated PHYs/clocks.
6. **Mandatory `mtd0`–`mtd7` Backup (Before Any Flash Write)**:
   - On the **live E1600**, `tag` (OpenWrt `mtd1` / stock `mtd2`) stores factory MAC0 (`a8:02:db:a3:a3:84`) at exact offset **`0x1e`** (matching H3600/E2631, unlike `materials/mtd2.bin` which had MAC0 at `0x00d0`), and `wifi` (OpenWrt `mtd2` / stock `mtd3`) holds a valid JFFS2 filesystem in EB 5 (`0xa0000`, `123,555` non-`0xFF` bytes) containing factory MT7915D `caldata` (`15 79` magic, extracted at boot via `11-mt76-caldata`). Full verified off-device backups of OpenWrt `mtd0`–`mtd7` (plus OOB for `Bootloader`/`tag`) were captured in Phase 2 before any flash writes.
7. **Dual-Slot `kernel2` Offset Verified as `0x2300000` (28 MiB Dual-Slot)**:
   - Live E1600 uses **`slot0` @ `0x00700000` (28 MiB, hdr `0x01fc0000`)** and **`slot1` @ `0x02300000` (28 MiB, hdr `0x03bc0000`)** — matching `zte-e2631-openwrt` (and differing from `materials/vmlinux-vn2.bin`'s `0x2000000` and PR #25469 H3600's `0x2700000`).
8. **SPI-NAND `FS35ND01G` (`0xcd 0xea`) Kernel Table Check**:
   - Live flash is `Foresee FS35ND01G-S1Y2QWFI100` (`0xcd 0xea`). Confirm `drivers/mtd/nand/spi/foresee.c` in Linux 6.18 recognizes `0xcd 0xea` (add a spinand entry if missing) before compiling Phase 2 `initramfs`.

---

## Document Index

| Document | Scope & Contents |
|---|---|
| [hardware-and-soc.md](./hardware-and-soc.md) | `ZX279128S` architecture, soft-float ABI, memory map, peripherals, E1600/H3601/H1600/H3600/E2631/Z500 comparison, UART guide & recon checklist |
| [device-tree-analysis.md](./device-tree-analysis.md) | Extracted DTB metadata, node-by-node vendor-to-mainline (`6.18`) mapping, critical DTS deltas, and a draft `zx279128s-zte-zxhn-e1600.dts` blueprint |
| [firmware-and-entrypoint.md](./firmware-and-entrypoint.md) | Byte-level dissection of `mtd1`–`mtd5`, `upgrade.bin`, `upgrade-brazil.bin`, OpenWrt entry paths (TFTP `uImage-ramboot`, dual-slot `cspboot`, `mkfactory`), and backup/recovery |
| [openwrt-porting-feasibility.md](./openwrt-porting-feasibility.md) | Upstream PR #25469 & community repo audit, subsystem gap matrix, risk register, on-device recon command sheet, and phased execution plan |
| [pre-build-checklist.md](./pre-build-checklist.md) | Actionable checkbox verification sheet (PCB, U-Boot, stock Linux DTS recon, backups, and host build prerequisites) to complete before compiling |
| [phase2-validation-report.md](./phase2-validation-report.md) | Phase 2 live hardware validation, verified `mtd0`–`mtd7` off-device backups, and automatic dual-band Wi-Fi bring-up report |
| [phase3-validation-report.md](./phase3-validation-report.md) | Phase 3 `v25.12.6` + Linux `6.18.55` migration, ACP coherent DMA, PPE/IDM offload, `mt76` `001`–`004` patches, curated `kmod-*.apk` build, and live throughput benchmarks |
| [phase4-dual-slot-blueprint.md](./phase4-dual-slot-blueprint.md) | Binary-verified `slot0`/`slot1`/`tag`/`userdata` backup analysis, dual-slot `sysupgrade` & trial/rollback design, and Stock CTCC Web UI upgrade feasibility verdict |
| [phase4-validation-report.md](./phase4-validation-report.md) | Phase 4 final release report: persistent dual-slot `25.12.6` artifacts, bad-block-safe NAND stack, live `sysupgrade`, rollback, throughput, and direct Stock CTCC Web UI upgrade validation |
| [stock-firmware-security-audit.md](./stock-firmware-security-audit.md) | Security audit of the stock CTCC `slot0` firmware documenting the pre-installed `/etc/enable` plain-HTTP root RCE backdoor (`php.long.ah.cn`) and CTCC MQTT/`ctcap` telemetry |
| [dts/upgrade-vn2.dts](./dts/upgrade-vn2.dts) | Decompiled vendor DTB from `upgrade.bin` (`V9.1.0P2_VN2`, 329 lines, SHA-256 `d5611520...`) |
| [dts/upgrade-brazil.dts](./dts/upgrade-brazil.dts) | Decompiled vendor DTB from `upgrade-brazil.bin` (`V9.1.0P3_ZT360`, byte-identical to `upgrade-vn2.dts`) |

---

## High-Level 4-Phase Porting Roadmap

1. **Phase 1 — Hardware Recon, UART & TFTP Validation — DONE**:
   - PCB inspected (`71999E1600V9_200500`), UART connected on `X1` (`115200 8N1`), full cold-boot log + U-Boot probing + TFTP download (`192.168.1.100` → `0x42000000`) captured in `logs/`.
2. **Phase 2 — Non-Destructive Read-Only TFTP `uImage-ramboot` Bring-Up & Full Flash Backup — DONE**:
   - Built `sanechips` `initramfs` `uImage-ramboot` (`0x48008000`) with `FS35ND01G` (`0xcd 0xea`) support and all 8 MTD partitions `read-only`. Pulled verified off-device backups of `mtd0`–`mtd7` (plus OOB for `Bootloader`/`tag`), validated Ethernet/LEDs/buttons, and fixed automatic `caldata` extraction for dual-band Wi-Fi 6. See [phase2-validation-report.md](./phase2-validation-report.md).
3. **Phase 3 — OpenWrt `v25.12.6` Migration, ACP Coherent DMA & PPE/IDM Offload — DONE**:
   - Migrated to pinned OpenWrt `v25.12.6` (`64900e756efa667774214f9c6b17c113222e01f7`) + Linux `6.18.55` via `scripts/apply-overlay-25.12.sh` + `overlay-25.12/` (keeping `upstream/openwrt` untouched as rollback). Enabled `acp@a20000` coherent DMA (`&pcie0`, `&pcie1`, `&gmac/idm`), PPE + Wi-Fi IDM offload (`# CONFIG_ZX_FFE is not set`), rebased `mt76` patches `001`–`004`, and built 11 baked-in + 143 modular `kmod-*.apk` packages. Validated live on hardware (235 Mbps Wi-Fi ↔ Wi-Fi, 230–318 Mbps Wi-Fi ↔ `lan2`, 100 Mbps ISP cap, 0 bytes written to flash). See [phase3-validation-report.md](./phase3-validation-report.md).
4. **Phase 4 — Persistent Flash / Dual-Slot Packaging, `sysupgrade` & Stock Web UI Upgrade — DONE**:
   - Packaged verified persistent `factory.bin` (`20,972,052` bytes, `0x40008000`, `11.12 MiB` JFFS2 `rootfs_data` overlay + `47 MiB` untouched `userdata`) and `phase4-initramfs.uImage` (`0x48008000`). Implemented end-to-end bad-block-safe NAND stack (`042` patch, `zx279128s-slotpart`, `e1600-fwslot`, E2631 `029`/`030`/`033`/`039`), `e1600-netune`, `99-e1600-tuning.conf`, and baked `libatomic1`/`libstdcpp6`. Validated live cold boot (256 MiB RAM), in-place `sysupgrade` (`serial 5 → 6`), `apk add iperf3` (**9,051 packages**), `459 / 587 Mbps` (peak `605 Mbps`) `iperf3`, 1-command rollback to stock CTCC (`serial=7`), and direct 1-step Stock CTCC Web UI upgrade (`serial=8`). See [phase4-validation-report.md](./phase4-validation-report.md).
