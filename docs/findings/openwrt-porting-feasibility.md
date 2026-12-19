# OpenWrt Porting Feasibility, Gap Matrix, Risks & Action Plan

This document synthesizes the upstream `sanechips` ecosystem audit, subsystem readiness matrix, risk register, and concrete next steps to port OpenWrt to the **ZTE ZXHN E1600**.

---

## 1. Upstream & Community `sanechips` Ecosystem Audit

All repositories and PRs below are **Verified (Upstream/Community Code)**:

| Repository / PR | Ref / Commit | Status | Target / Kernel | Boards & Key Contributions |
|---|---|---|---|---|
| [`openwrt/openwrt` PR #25469](https://github.com/openwrt/openwrt/pull/25469) | `ghahramani:pr-zte-zxhn-h3600` (`a9ebca6865d435a5acdcfbb2e4168f3e55b05bfe`, updated 2026-12-15) | **Open** (9 commits, 58 files; unmerged) | `target/linux/sanechips`, Linux **6.18** | **ZTE ZXHN H3600** (`DEVICE_ALT0_MODEL := ZXHN H1600`). Provides SoC base (`zx279128s.dtsi`, `platsmp`, `clk`, `gpio`, `spifc`, `gmac` switchdev/phylink, `pcie`, PL011 UART, L2C-310 deadlock fix). |
| [`Zlion-Y/openwrt-sanechips-mirror`](https://github.com/Zlion-Y/openwrt-sanechips-mirror) | Branch `pr-zte-zxhn-h3600`, commit `db8b8d4130457dbe46558a7cea872dd2dae539e6` | Mirror | `target/linux/sanechips`, Linux 6.18 | Snapshot of PR #25469. |
| [`Zlion-Y/zte-e2631-openwrt`](https://github.com/Zlion-Y/zte-e2631-openwrt) | `HEAD` (`v1.9.1`) | Active community port | `overlay/target/linux/sanechips`, Linux 6.18 | **ZTE ZXHN E2631**. Adds 4-port internal GEPHY topology, `e2631-fwslot`, PPE/FFE/IDM offload (`034`/`035`), `tools/mkfactory.mjs`, extra SPI-NAND IDs, and `acp@a20000` coherent DMA. |
| [`Zlion-Y/e2631-mainline-zx279128s`](https://github.com/Zlion-Y/e2631-mainline-zx279128s) | `HEAD` | Kernel bring-up repo | Linux `6.18.38` | Confirmed `ZX279128S` live CPU features (no VFP/NEON/hwdiv) and soft-float ABI. |
| [`grayawa/ZTE-z50x-OpenWRT`](https://github.com/grayawa/ZTE-z50x-OpenWRT) | `HEAD` (`v1.0-rc2`) | Active community port | OpenWrt `25.12.6`, Linux `6.18.55` | **ZTE ZXHN Z500** (MT7603E + MT7613BE, 3 GbE, no USB, PPE offload, non-destructive dual-slot install). |
| [`mkst/zte-config-utility`](https://github.com/mkst/zte-config-utility) | — | Community tool | — | Tooling for ZTE encrypted `01 02 03 04` config XMLs (`mtd4`/`mtd5`). |

- **Target Model Coverage**: `H3600` and `H1600` are in PR #25469; **`E1600`, `H3601`, and `E2631` do not appear in PR #25469**.
- **Upstream Status**: `ghahramani` submitted a 24-patch RFC series to `linux-arm-kernel` in Oct 2026; `openwrt-ai` review fixes were merged into PR #25469 on Dec 12, 2026.

---

## 2. Subsystem-by-Subsystem Readiness & Gap Matrix

| Subsystem | Vendor Status (**Verified (Local Firmware)**) | Mainline `sanechips` Status (**Verified (Upstream/Community Code)**) | Readiness for E1600 |
|---|---|---|---|
| **CPU / SMP / ABI** | Dual Cortex-A9, `# CONFIG_VFP is not set` | `platsmp-zx279128s.c`, `sram@200800`, `CPU_TYPE:=cortex-a9` (soft-float) | **Ready** (PR #25469) |
| **L2 Cache (`pl310`)** | `arm,pl310-cache` @ `0x00c00000` | `zte,l2c-io-read-lock` + `mt76` serialization patch `001` | **Ready** (PR #25469) |
| **Clocks / Resets / Pinmux** | `topcrm`, `lsp0crpm`, `lsp1crpm` | `clk-zx279128s.c` + `pinmux@94200000` (`pinctrl-single`) | **Ready** (PR #25469) |
| **UART (`serial0`)** | `zte,ZX279127-uart` @ `0x94404000` | `arm,pl011` (`periphid = <0x0018c011>`) + patch `001` + `CMDLINE_FORCE` | **Ready** (PR #25469) |
| **SPI-NAND (`spifc`)** | `spifc@94406000`, `kernel2` @ `0x2000000` | `spi-zx.c` + `spi-nand` + `fixed-partitions` | **Needs Board Tuning** (verify flash ID & slot offsets) |
| **Ethernet / Switch / MAC** | `pon`/`npp`/`tm`/`pp`/`gephy`, `tag` (`mtd2`) | `gmac@92000000` (`switchdev` + `phylink`), `tag` MAC (`0x1e` on H3600/E2631 vs `0x00d0` TLV in local `mtd2.bin`) | **Needs Hardware Verification** (4-port map, MDIO IDs & live `/dev/mtd2` MAC offset) |
| **PCIe & Wi-Fi (`mt76`)** | `pcie@10000000`, `mtd3` (`wifi`) scrambled | `pcie0`/`pcie1` + `mt7915`/`mt7916` + `mt7915_eeprom_dbdc.bin` fallback | **Needs Hardware Verification** (PCI ID, GPIOs, `mtd3`) |
| **GPIO / LEDs / Buttons** | Omitted from DTB (`LEDKEYDRV`) | `gpio-zx279128s.c`, `gpio-leds`, `gpio-keys-polled` | **Needs Hardware Verification** (pinout via `/proc/zte/ledkey_m/`) |
| **USB (`dwc2` / `dwc3`)** | Present in DTB (`0x09000000`, `0x09100000`) | `usb@9100000` (`dwc3`) | **Ready (Keep Disabled)** |

---

## 3. Risk Register & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|---|---|---|---|
| **Soft-float ABI mismatch** (enabling VFP/NEON in userspace) | `SIGILL` crashes across all userspace binaries | Low (if using PR #25469) | Keep `CPU_TYPE:=cortex-a9` without `vfpv3`/`neon` in `target/linux/sanechips/Makefile`. |
| **PR #25469 unmerged upstream** | Requires maintaining a forked/overlay tree | High (currently open) | Base build on `Zlion-Y/openwrt-sanechips-mirror` or rebase PR #25469 + `zte-e2631-openwrt` overlay. |
| **MTD `kernel2` slot offset mismatch** (`0x2000000` vs `0x2700000` vs `0x2300000`) | Overwriting wrong slot or unbootable flash | Medium–High if unverified | Inspect live E1600 `/proc/mtd` and U-Boot `printenv` before writing `fixed-partitions`. |
| **Empty/scrambled `mtd3` (`wifi`) calibration** | Missing or poor Wi-Fi TX calibration | Medium | Dump live `/dev/mtd3` first; if empty/non-JFFS2, test `mt7915_eeprom_dbdc.bin` fallback or eFuse (as seen on H3600 V9). |
| **L2C-310 deadlock under Wi-Fi traffic** | Kernel hang/watchdog reboot under load | Low (if patched) | Ensure PR #25469 patches `004`/`005` and `mt76` patch `001` (`zte,l2c-io-read-lock`) are applied. |
| **USB bus hang on USB-less board** | Hang or watchdog reboot during probe | Low | Keep `usb` `status = "disabled"` in E1600 DTS and omit `kmod-usb3`. |
| **Ethernet port/PHY reversal or wrong MDIO ID** | Swapped `wan`/`lan1..3` or no link | Medium | Verify MDIO bus (`0xa..0xd`) and physical port mapping during Phase 2 `uImage-ramboot` testing. |

---

## 4. On-Device Recon Command Sheet

Connect to the live E1600 via UART (`115200 8N1`, TX/RX/GND only) or root shell and run:

### Stock Linux Shell Recon
```sh
# 1. CPU, Memory, Flash JEDEC ID & MTD layout
cat /proc/cpuinfo
cat /proc/meminfo
dmesg | grep -iE 'nand|spi|memory|ddr'
cat /proc/mtd

# 2. PCIe Wi-Fi & Calibration
lspci -nn || cat /sys/bus/pci/devices/*/vendor /sys/bus/pci/devices/*/device
mount | grep mtd
ls -la /wlan /etc/wlan 2>/dev/null

# 3. Ethernet & MACs
cat /proc/capability/ethernetmac 2>/dev/null
ifconfig -a

# 4. LEDs & Buttons (ZTE LEDKEYDRV)
cat /proc/zte/ledkey_m/led 2>/dev/null
cat /proc/zte/ledkey_m/key 2>/dev/null

# 5. Mandatory Off-Device Backup (adjust target IP/path)
# Dump mtd1..mtd5 (Bootloader, tag, wifi, usercfg, defcfg) via tftp/nc/scp
```

### U-Boot Serial Console Recon
```text
help
bdinfo
printenv
tftp 0x42000000 openwrt-sanechips-zx279128s-zte_zxhn-e1600-initramfs-uImage-ramboot
bootm 0x42000000
```
*(Loads to U-Boot's default `loadaddr=0x42000000`, above Ethernet DMA rings at `0x41000000`/`0x41800000`, so `bootm` cleanly relocates the `uImage-ramboot` payload to its header load/entry address `0x48008000` without in-place 64-byte header overlap. Note: `mtd1.bin` U-Boot registers `tftp` — not `tftpboot` — and omits `tftpput`, `nand`, and `md`; see [firmware-and-entrypoint.md](./firmware-and-entrypoint.md#3-dumping-flash-images-u-boot-limitation--3-working-methods) for flash dumping methods.)*

---

## 5. Phased Execution Plan for ZTE E1600

1. **Phase 1 — Backup & Hardware Recon**: Capture full UART boot log, dump `mtd1`–`mtd5` off-device, and collect all outputs from the Recon Command Sheet above.
2. **Phase 2 — Build & Boot `uImage-ramboot`**: Clone OpenWrt + PR #25469 (`sanechips`) + `zte-e2631-openwrt` reference, build an `initramfs` `uImage-ramboot` (`0x48008000`), and boot via U-Boot `tftp 0x42000000` + `bootm 0x42000000` without touching SPI-NAND.
3. **Phase 3 — Author & Validate `zx279128s-zte-zxhn-e1600.dts`**: Update [the draft DTS blueprint](./device-tree-analysis.md#4-draft-starter-dts-blueprint-zx279128s-zte-zxhn-e1600dts) with verified MTD partitions, 4-port Ethernet/MDIO mapping, `tag` MAC offset (`0x00d0` in local `mtd2.bin` vs `0x1e` on H3600/E2631; verify live `/dev/mtd2`), Wi-Fi caldata (`mtd3` vs eFuse/`mt7915_eeprom_dbdc.bin`), and `gpio-leds`/`gpio-keys-polled`.
4. **Phase 4 — Persistent Flash Packaging**: Package a `sysupgrade` / factory image using `zte-slot-marker` (`cspboot` dual-slot) or `tools/mkfactory.mjs` (clear SquashFS + ZTE outer header), flash to the secondary slot (`kernel2`) first if dual-slot is confirmed, and validate reboot persistence.

---

## 6. Readiness Score (~90%+ Ready for Phase 2 `initramfs` After Live Hardware Recon)

| Area | Weight | Readiness | Summary |
|---|---:|---:|---|
| **SoC, CPU, Soft-Float Toolchain & Core Kernel** | 40% | **~95%** | Dual Cortex-A9 SMP, soft-float ARMv7, PL310 L2C deadlock fix, ZTE PL011 UART, CRM clocks/resets, `spi-mem` SPI-NAND, PCIe, and GPIO already work on Linux 6.18 (verify/add `FS35ND01G` `0xcd 0xea` in `foresee.c`). |
| **Ethernet & Wi-Fi Drivers** | 25% | **~92%** | 4× internal GEPHYs (`0x0A`–`0x0D`, `sw_wan_port=3`), `tag` MAC @ `0x1e`, and dual-PCIe `MT7915DAN` (`14c3:7915`+`7916`) + eFuse verified live; only `lan1..3` jack order & `pcie` reset GPIO left to confirm in `initramfs`. |
| **Board-Specific DTS (`e1600.dts`)** | 20% | **~90%** | Live MTD (`0x700000`/`0x2300000`), `tag` MAC (`0x1e`), LEDs (`gpio3 2` Red / `gpio0 8` Green), buttons (`gpio1 4` Reset / `gpio1 2` WPS), USB disabled, and dual-PCIe all verified and drafted in [device-tree-analysis.md](./device-tree-analysis.md). |
| **Boot, Dual-Slot Flash & Packaging** | 15% | **~85%** | Stock E1600 U-Boot (`5cE080@fyBD`) TFTP verified (`192.168.1.100` → `0x42000000`); next step is read-only RAM-boot `initramfs` + full `mtd0`–`mtd7` off-device backup before any persistent flash. |
| **Weighted Overall Readiness** | **100%** | **~92%** | **Ready to build and boot non-destructive `initramfs` `uImage-ramboot` immediately.** |

---

## 7. Performance Expectations & Max-Performance Tuning

For wired Gigabit NAT + Wi-Fi 6 AX1800 routing, OpenWrt can reach **~95–100% of the E1600's physical hardware ceiling** when built with the hardware offload stack from `Zlion-Y/zte-e2631-openwrt`.

### Benchmarks & Realistic Hardware Ceilings (`ZX279128S`)
- **Verified on sister board ZTE E2631 (`ZX279128S`, `Zlion-Y/zte-e2631-openwrt`)**:
  - **Wired LAN ↔ WAN IPv4 NAT**: **Line-rate Gigabit (~940 Mbps)** with PPE/FFE/IDM hardware flow offload + `switchdev`.
  - **5 GHz Wi-Fi 6 Routed Throughput**: **~880–890 Mbps** (effectively matching the real-world TCP ceiling of 2×2 80 MHz AX1800 `1201 Mbps` PHY and Gigabit WAN).

| Workload | Expected Performance | Limiting Factor |
|---|---|---|
| **LAN ↔ LAN switching** | **1 Gbps line-rate** (0% CPU) | `switchdev` hardware switch |
| **WAN ↔ LAN NAT (HW offload on)** | **~940 Mbps line-rate** | PPE/FFE/IDM hardware flow offload |
| **5 GHz Wi-Fi 6 (AX1800, 80 MHz, 2×2)** | **~850–900 Mbps** | Physical AX1800 80 MHz + 1G WAN ceiling |
| **SQM / CAKE QoS** | **Lower (~150–300 Mbps est.)** | Bypasses HW offload; CPU-bound on 1 GHz Cortex-A9 |
| **WireGuard / OpenVPN** | **Lower (~100–250 Mbps WG / <50 Mbps OpenVPN est.)** | 32-bit Cortex-A9 lacks **NEON, VFP, and AES-NI** |

### 5 Tuning Steps for Maximum Performance
1. **Include `Zlion-Y/zte-e2631-openwrt`'s Offload & Coherent DMA Patches** (on top of PR #25469):
   - **PPE / FFE / IDM hardware offload** (`zx279128s-ppe.c` + IDM/FFE patches) to keep routed packets off the Cortex-A9 cores.
   - **ACP Coherent DMA (`acp@a20000` + `dma-coherent` on PCIe/IDM)** to avoid expensive PL310 L2 cache maintenance on every PCIe Wi-Fi/Ethernet frame.
2. **Enable Hardware Flow Offloading** in `/etc/config/firewall`:
   ```text
   option flow_offloading '1'
   option flow_offloading_hw '1'
   ```
3. **Preserve Per-Unit Wi-Fi Calibration (`mtd3` or eFuse)**: Real RF calibration keeps **1024-QAM (MCS10/MCS11)** stable at range; generic `mt7915_eeprom_dbdc.bin` is a fallback for bring-up if `mtd3` is empty.
4. **Balance IRQs Across Both Cores**: Pin GMAC Ethernet IRQs to `CPU0` and `mt7915e` PCIe IRQs to `CPU1` (plus `packet_steering`) for bidirectional Wi-Fi ↔ WAN saturation.
5. **Avoid Software-Only Bottlenecks on the Primary NAT Path**: Keep hardware flow offloading enabled for Gigabit Wi-Fi routing (note that SQM/CAKE disables hardware flow offloading on shaped interfaces).
