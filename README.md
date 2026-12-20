# ZTE ZXHN E1600 OpenWrt 25.12.6 Port

<p align="center">
  <img src="assets/zte-zxhn-e1600.jpg" alt="ZTE ZXHN E1600 Router" width="360">
</p>

Production-tested **OpenWrt 25.12.6** (`Linux 6.18.55`) port for the **ZTE ZXHN E1600** (PCB `71999E1600V9_200500`, Sanechips/ZTE `ZX279128S`), built on `target/linux/sanechips` from [OpenWrt PR #25469](https://github.com/openwrt/openwrt/pull/25469) and [Zlion-Y/zte-e2631-openwrt](https://github.com/Zlion-Y/zte-e2631-openwrt).

> **Status: Ready for Daily Use**  
> Persistent dual-slot SPI-NAND boot, live OpenWrt `sysupgrade`, 1-command rollback to stock CTCC, and **direct 1-step Stock CTCC Web UI flashing (no UART or `initramfs` required)** are all verified on real hardware.

---

## Story & Motivation

I bought this ZTE ZXHN E1600 cheap off an online marketplace as a hands-on **educational project in embedded Linux hacking**. Once it arrived, I noticed it was a secondhand China Telecom (`CTCC`) ISP router. Before ever trusting it on my network, I opened the case, hooked up a UART console, dumped the flash, and audited the stock firmware.

What I found turned this from a fun side project into a real necessity:
- **Unauthenticated plain-HTTP root RCE backdoor (`/etc/enable`)**: Launched on every boot by `/etc/init.norm`, it enables LAN Telnet with hardcoded reseller credentials (`visitor` / `wang@df.75`), polls `http://php.long.ah.cn/route/e1600.php` over plain HTTP (no TLS, no signature check), saves the response to `/tmp/upgrade.sh`, and executes it as **`root`**.
- **Active China Telecom (`CTCC`) cloud telemetry**: Stock `cspd`, `libmqtt.so`, and `ctcap` (`appd`) maintain persistent MQTT telemetry sessions and download remote `.ipk` plugins.

Full binary-verified evidence is documented in [docs/findings/stock-firmware-security-audit.md](docs/findings/stock-firmware-security-audit.md). Rather than running a compromised ISP image, I decided to port clean, source-built **OpenWrt 25.12.6 (`Linux 6.18.55`)** to it myself. It turned a cheap Wi-Fi 6 router into a fast, trustworthy daily driver while teaching me real-world embedded Linux bring-up (SPI-NAND bad-block handling, Device Tree authoring, dual-slot bootloaders, Cortex-A9 ACP coherent DMA, and hardware NAT offload).

---

## Hardware Teardown & UART Pinout

| Top View (`71999E1600V9_200500`) | Bottom View |
|---|---|
| ![ZTE ZXHN E1600 PCB Top View](assets/top-view.jpg) | ![ZTE ZXHN E1600 PCB Bottom View](assets/bottom-view.jpg) |

### UART Header (`X1`: `115200 8N1`, `3.3V` TTL)

From **left to right** (or **bottom to top** looking at the top view PCB):

| Pin | Signal | Connection |
|---|---|---|
| 1 | **`3V3`** | **Do NOT connect** when powering the router via its DC adapter |
| 2 | **`TX`** | Connect to USB-TTL **`RX`** |
| 3 | **`RX`** | Connect to USB-TTL **`TX`** |
| 4 | **`GND`** | Connect to USB-TTL **`GND`** |

---

## Hardware & Feature Summary

| Feature | Details |
|---|---|
| **SoC / ABI** | Sanechips/ZTE `ZX279128S` (silkscreen `ZX279128R`), dual-core 1 GHz Cortex-A9, **soft-float ARMv7** (no VFP/NEON) |
| **OpenWrt / Kernel** | **`OpenWrt 25.12.6`** + **`Linux 6.18.55`** SMP |
| **Memory** | Full **256 MiB RAM** on flash boot (`248,312 kB` total, `121.2 MiB` `/tmp`, `vm.min_free_kbytes=16384`) |
| **Storage Layout** | **128 MiB SPI-NAND** (`Foresee FS35ND01G`, `0xcd 0xea`) with dual 28 MiB slots (`slot0` @ `0x00700000`, `slot1` @ `0x02300000`) and full bad-block-skipping support |
| **Writable Space** | **`11.12 MiB` JFFS2 `rootfs_data` overlay** (`10.4 MiB` free after first boot) + opt-in **47 MiB UBIFS `extroot`** (`mtd10`, `37.5 MiB` usable wear-leveled `/overlay`, survives `sysupgrade`) |
| **Wireless** | Dual-band **Wi-Fi 6 AX1800** (`MT7915DAN` + `MT7975DN`, dual-PCIe `14c3:7915` / `14c3:7916`, automatic factory `caldata` from read-only `wifi` JFFS2). Measured `235 Mbps` Wi-Fi-to-Wi-Fi (~470 Mbps one-way radio) and `230-318 Mbps` bridged Wi-Fi-to-LAN. |
| **Hardware Offload** | **ACP coherent DMA** (`&pcie0`, `&pcie1`, `&gmac/idm`) + **PPE/IDM offload** + `e1600-netune` (dual-core IRQ/RPS/XPS, PAUSE off, GRO on) |
| **Ethernet** | 4x GbE (`lan1`-`lan3` + `wan`, internal GEPHYs @ MDIO `0x0A`-`0x0D`). Measured `459 Mbps` TX / `587 Mbps` RX (peak `605 Mbps`) router-generated `iperf3` on `lan2`. |
| **Official Feeds** | `apk update && apk add` works out of the box from official `25.12.6` `arm_cortex-a9` feeds (**9,051 packages**). `libatomic1` and `libstdcpp6` are baked in, plus 142 optional `kmod-*.apk` packages built for offline/local install. |
| **Safety** | `Bootloader` (`mtd0`), `tag` (`mtd1`), `wifi` (`mtd2`), `usercfg` (`mtd3`), `defcfg` (`mtd4`), and `slot1-header` are strictly `read-only;` in DTS. Stock `slot0` stays intact for instant rollback. |

---

## Quick Install

Prebuilt verified images (plus the optional 142-package `kmod-*.apk` bundle) are available under **GitHub Releases**, and are also generated locally in the gitignored `out/` directory when building from source:

- **Factory / `sysupgrade` / Stock Web UI image**: `openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin` (`20,972,052` bytes, SHA-256 `78a9696b01984aee671a727f1566fd9b8a72ef734bd1d4a0402dd78419f1dcb3`)
- **RAM-boot installer / recovery image**: `openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-phase4-initramfs.uImage` (`8,126,123` bytes, Load/Entry `0x48008000`, SHA-256 `78d7940ab8b2c6a7d59c6ecba50f93f0335bb09262409db71a95f7763f7f0ae3`)

> [!WARNING]
> **Keep the `WAN` port physically unplugged** while booted into the stock CTCC firmware (`slot0`), because stock `/etc/enable` attempts to pull and execute remote scripts over plain HTTP. Connect only your PC to a LAN port during the upgrade.

### Method 1: Direct Stock CTCC Web UI Upgrade (Recommended, No UART Required)

1. Disconnect the router's `WAN` cable and connect your PC to a LAN port.
2. Log in to the Stock CTCC E1600 Web UI and open the firmware upgrade page.
3. Upload:
   ```text
   openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin
   ```
4. Wait for the router to flash and reboot automatically.
   - Stock `/bin/fw_flashing` skips bad blocks natively, writes OpenWrt to the inactive **`slot 1`** with a higher `serial`, and reboots straight into OpenWrt `25.12.6` at `http://192.168.1.1` (`root`, empty password).
   - Stock CTCC in **`slot 0`** remains untouched as an emergency fallback.

### Method 2: UART + TFTP RAM-Boot Installer

Use this path if you want to back up flash (`mtd0`-`mtd7`) off-device first or recover via serial console (`X1`, `115200 8N1`, interrupt U-Boot with `1`).

```text
# On U-Boot prompt (TFTP server at 192.168.1.100):
setenv ipaddr 192.168.1.1
setenv serverip 192.168.1.100
tftp 0x42000000 openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-phase4-initramfs.uImage
bootm 0x42000000
```

Once OpenWrt `initramfs` boots in RAM:
1. Back up `mtd0`-`mtd7` off-device and verify SHA-256 sums before writing.
2. Free temporary RAM (`for s in uhttpd wpad dnsmasq odhcpd rpcd; do /etc/init.d/$s stop; done; rmmod mt7915e`), copy `openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin` to `/tmp/`, verify it, and install into `slot 1`:
   ```sh
   e1600-fwslot check /tmp/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin
   E1600_BACKUP_DIR=/tmp e1600-fwslot install \
     /tmp/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin \
     --slot 1 --replace-other-system
   reboot
   ```

> **Note**: Always use Load/Entry **`0x48008000`** (`phase4-initramfs.uImage`) for TFTP `bootm`. Loading at `0x40008000` collides with U-Boot GMAC DMA buffers.

---

## Optional: Enable 47 MiB UBIFS `extroot` (`37.5 MiB` Usable `/overlay`)

The E1600 has a completely blank 47 MiB NAND region (`0x03f00000` to `0x06e00000`, `mtd10` `userdata`) right behind both firmware slots, well clear of stock `ctcap`/`status`. It ships untouched by default; to expand `/overlay` from `11.1 MiB` JFFS2 to **`37.5 MiB` wear-leveled UBIFS** (which also preserves configs and packages across future `sysupgrade`s), run:

```sh
e1600-userdata-init --plan     # verify mtd10 geometry (read-only)
e1600-userdata-init --auto     # format blank userdata as UBI/UBIFS (skips bad blocks)
/etc/init.d/e1600-userdata start  # migrate current /overlay config & enable extroot
sync && reboot
```

After reboot, `df -h /overlay` will show `/dev/ubi0_0` mounted on `/overlay` (`37.5M` total, `35.5M` free). On future `sysupgrade`s, `/etc/init.d/e1600-userdata` detects the existing verified UBIFS volume and re-enables `extroot` automatically on next reboot.

---

## Upgrading OpenWrt

Use the same `squashfs-factory.bin` image for future in-place upgrades via **LuCI** (`System -> Backup / Flash Firmware`) or CLI:

```sh
sysupgrade /tmp/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin
```

- `sysupgrade` rewrites **only the currently running OpenWrt slot** in place while keeping the stock fallback slot and all factory partitions (`Bootloader`, `tag`, `wifi`, `usercfg`, `defcfg`) untouched.
- **Back up your configuration first** (LuCI `Generate archive` or `sysupgrade -b /tmp/backup.tar.gz`), or place persistent packages and data on the untouched 47 MiB `userdata` partition (`mtd10`) via UBIFS `extroot`.

---

## Rollback, Trial Mode & Recovery

- **1-Command Rollback to Stock CTCC**:
  ```sh
  e1600-fwslot switch && reboot
  ```
  Bumps the stock slot's 4-byte `verhdr.serial` without touching its kernel or rootfs and reboots straight into stock CTCC. *(Keep `WAN` unplugged when booting stock.)*
- **Opt-In Trial Mode**:
  Create `/etc/e1600-trial-arm` (`touch /etc/e1600-trial-arm`) to arm the 600-second automatic rollback timer (`e1600-trial`). Run `e1600-commit` (writes `/etc/e1600-accepted`) to disarm it and keep the current slot, or let the timer expire to automatically switch back to stock `slot 0`.
- **UART Recovery**:
  Because `Bootloader` (`mtd0`) is read-only and never overwritten, you can always interrupt U-Boot over UART (`115200 8N1`), TFTP-boot `phase4-initramfs.uImage`, and run `e1600-fwslot info`, `e1600-fwslot switch`, or `e1600-fwslot install` to recover.

---

## Reproducible Build From Source

Keep the upstream submodules clean; all E1600 changes live in `overlay/`, `overlay-25.12/`, `configs/`, and `scripts/`.

```sh
# 0. Clone with all upstream submodules
git clone --recurse-submodules https://github.com/rdhwan/zte-e1600-openwrt.git
cd zte-e1600-openwrt

# 1. Apply Linux 6.18 bridge, E2631 patches, and E1600 overlays onto upstream/openwrt-25.12
./scripts/apply-overlay-25.12.sh

# 2. Load the diffconfig and build
cp configs/e1600-phase4-25.12.diffconfig upstream/openwrt-25.12/.config
make -C upstream/openwrt-25.12 defconfig
make -C upstream/openwrt-25.12 -j"$(nproc)"

# 3. Verify headers, CRCs, Load/Entry addresses, FDT invariants, soft-float ABI & packages.adb vermagic
./scripts/verify-phase4-images.sh \
  upstream/openwrt-25.12/bin/targets/sanechips/generic/openwrt-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin \
  upstream/openwrt-25.12/bin/targets/sanechips/generic/openwrt-sanechips-generic-zte_zxhn-e1600-initramfs.uImage
```

---

## Repository Layout

| Path | Purpose | Tracked |
|---|---|---|
| `upstream/openwrt` | Shallow git submodule (`Zlion-Y/openwrt-sanechips-mirror`, branch `pr-zte-zxhn-h3600`) | Submodule |
| `upstream/zte-e2631-openwrt` | Shallow git submodule (`Zlion-Y/zte-e2631-openwrt`, branch `main`) | Submodule |
| `upstream/openwrt-25.12` | Shallow git submodule (`openwrt/openwrt`, exact tag `v25.12.6`, `64900e756efa`) | Submodule |
| `assets/` | Hardware exterior and PCB top/bottom teardown photos | Yes |
| `overlay/` | Base E1600 kernel patches, DTS, and `base-files` overlays | Yes |
| `overlay-25.12/` | `v25.12.6` overlays: bad-block-safe `042` patch, `zx279128s-slotpart.c`, `e1600-fwslot`, `e1600-mkfactory.mjs`, `e1600-userdata` UBIFS extroot, rebased `mt76` `001`-`004`, DTS, and `Makefile.e1600` | Yes |
| `configs/` | OpenWrt `.config` fragments (`e1600-phase4-25.12.diffconfig`) and non-secret 532-byte `verhdr` seed | Yes |
| `scripts/` | `apply-overlay-25.12.sh`, `verify-phase4-images.sh`, `verify-ramboot.sh`, `apply-overlay.sh` | Yes |
| `docs/` | Hardware findings, DTS analysis, porting reports, and stock firmware security audit | Yes |
| `logs/` | Sanitized UART cold-boot, U-Boot probing, and OpenWrt validation logs | Yes |
| `plans/` | Milestone plans for Phase 1-4 | Yes |
| `LICENSE` / `NOTICE` | `GPL-2.0-only` license and upstream/third-party attribution notice | Yes |
| `out/` | Local build output directory containing compiled `.bin` and `.uImage` images | Ignored |
| `backups/` | Off-device `nanddump` flash backups (`mtd0`-`mtd7`) | Ignored |
| `materials/` | Vendor firmware dumps and conversion files | Ignored |

## Documentation

- [docs/findings/stock-firmware-security-audit.md](docs/findings/stock-firmware-security-audit.md): Security audit of the stock CTCC `/etc/enable` HTTP RCE backdoor and MQTT telemetry
- [docs/findings/README.md](docs/findings/README.md): Hardware summary, gotchas, index, and 4-phase roadmap
- [docs/findings/phase4-validation-report.md](docs/findings/phase4-validation-report.md): Final persistent release and live hardware validation report
- [docs/findings/phase4-dual-slot-blueprint.md](docs/findings/phase4-dual-slot-blueprint.md): Dual-slot layout, bad-block map, `sysupgrade`, and trial/rollback design
- [docs/findings/phase3-validation-report.md](docs/findings/phase3-validation-report.md): OpenWrt `v25.12.6` migration, ACP coherent DMA, and PPE/IDM offload benchmarks
- [docs/findings/phase2-validation-report.md](docs/findings/phase2-validation-report.md): Initial read-only RAM-boot bring-up and verified backups

---

## Credits, Attribution & License

This port would not exist without the upstream SoC, offload, and dual-slot work of the OpenWrt and Sanechips community:

- **[OpenWrt Project (`v25.12.6`)](https://github.com/openwrt/openwrt)**: Base OS, buildsystem, `mac80211`/`mt76` stack, and official `25.12.6` `arm_cortex-a9` package feeds (`GPL-2.0-only`).
- **[OpenWrt PR #25469 (`target/linux/sanechips`)](https://github.com/openwrt/openwrt/pull/25469)** by **Navid Ghahremani** and contributors (mirrored at **[Zlion-Y/openwrt-sanechips-mirror](https://github.com/Zlion-Y/openwrt-sanechips-mirror)**): Core Linux `6.18` `ZX279128S` platform, SMP, clocks/reset, PL011 UART, SPI-NAND, GMAC/switch/MDIO, PCIe, and PL310 L2C read serialization.
- **[Zlion-Y/zte-e2631-openwrt](https://github.com/Zlion-Y/zte-e2631-openwrt)** by **Zlion-Y**, **Sheldon Qi** (`mt76` coherent MMIO sync optimization), and contributors: ACP coherent DMA (`zx279128s.c`), PPE + Wi-Fi IDM offload, JFFS2/Foresee/bad-block kernel patches (`029`/`030`/`031`/`033`/`036`/`039`), and the upstream basis for `e1600-fwslot`, `e1600-mkfactory.mjs`, `zx279128s-slotpart.c`, `platform.sh`, `e1600-netune`, and `e1600-trial`.
- **Sanechips / ZTE Community**: `cnjn` (`right.com.cn` thread-8486503, GEPHY PAUSE-frame findings), `zwzzrl` (`netdev_max_backlog` tuning), and `grayawa/ZTE-z50x-OpenWRT`.

**License**: This repository is licensed under the **GNU General Public License v2.0 only (`GPL-2.0-only`)** (see [LICENSE](LICENSE)). Board DTS files are dual-licensed `GPL-2.0-only OR BSD-2-Clause`. See [NOTICE](NOTICE) for full component provenance and third-party notices (including the non-executable 532-byte `configs/e1600-verhdr-seed.bin` interoperability header template).
