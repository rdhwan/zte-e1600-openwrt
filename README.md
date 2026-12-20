# ZTE ZXHN E1600 — OpenWrt 25.12.6 Port

Production-validated **OpenWrt 25.12.6** (`Linux 6.18.55`) port for the **ZTE ZXHN E1600** (`71999E1600V9_200500`, Sanechips/ZTE `ZX279128S`), built on `target/linux/sanechips` from OpenWrt PR #25469 and `zte-e2631-openwrt`.

> **Status: Phase 4 Complete — Ready for Daily Use**  
> Persistent dual-slot SPI-NAND boot, live `sysupgrade`, 1-command rollback to stock CTCC, and **direct 1-step Stock CTCC Web UI flashing (no UART or `initramfs` required)** are all verified on live hardware.

---

## Hardware & Feature Summary

| Feature | Details |
|---|---|
| **OpenWrt / Kernel** | `OpenWrt 25.12.6` + `Linux 6.18.55` (dual-core SMP soft-float ARMv7 Cortex-A9, no VFP/NEON) |
| **Memory** | Full **256 MiB RAM** on flash boot (`248,312 kB` total, `121.2 MiB` `/tmp`, `vm.min_free_kbytes=16384`) |
| **Storage Layout** | **128 MiB SPI-NAND** (`FS35ND01G`) with dual 28 MiB slots (`slot0` @ `0x00700000`, `slot1` @ `0x02300000`) |
| **Writable Space** | **`11.12 MiB` JFFS2 `rootfs_data` overlay** (`10.4 MiB` free after first boot) + **`47 MiB` untouched `userdata`** (`mtd10`, ready for UBIFS `extroot`) |
| **Wireless** | Dual-band **Wi-Fi 6 AX1800** (`MT7915DAN` + `MT7975DN`, dual-PCIe `14c3:7915` / `14c3:7916`, automatic factory `caldata` from RO `wifi` partition) |
| **Hardware Offload** | **ACP coherent DMA** (`&pcie0`, `&pcie1`, `&gmac/idm`) + **PPE/IDM offload** + `e1600-netune` (dual-core IRQ/RPS/XPS, PAUSE off, GRO on) |
| **Ethernet** | 4× GbE (`lan1`–`lan3` + `wan`, internal GEPHYs @ MDIO `0x0A`–`0x0D`) — measured `459 Mbps` TX / `587 Mbps` RX (peak `605 Mbps`) router-generated `iperf3` on `lan2` |
| **Official Feeds** | `apk update && apk add` works out of the box from official `25.12.6` feeds (**9,051 packages**); `libatomic1` and `libstdcpp6` are baked in |
| **Safety** | `Bootloader` (`mtd0`), `tag` (`mtd1`), `wifi` (`mtd2`), `usercfg` (`mtd3`), `defcfg` (`mtd4`), and `slot1-header` are strictly `read-only;` in DTS; stock `slot0` stays intact for instant rollback |

---

## Quick Install

Build outputs are placed in the untracked `out/` directory:
- **Factory / `sysupgrade` / Stock Web UI image**: `out/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin` (`20,972,052` bytes, SHA-256 `1cab85c6f7d62999b8352d4a080e0c58e9c2ad77ab460fdab6a8f0dec502277e`)
- **RAM-boot installer / recovery image**: `out/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-phase4-initramfs.uImage` (`8,123,659` bytes, Load/Entry `0x48008000`, SHA-256 `da989804df4c1a9faa2d07045877f96bfb234d6f0d85dcbba83029cb537567f2`)

### Method 1: Direct Stock CTCC Web UI Upgrade (Recommended — No UART Required)

1. Log in to the Stock CTCC E1600 Web UI.
2. Navigate to the firmware upgrade page and upload:
   ```text
   openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin
   ```
3. Wait for the router to flash and reboot automatically.
   - The stock updater (`/bin/fw_flashing`) skips bad blocks natively, writes OpenWrt to the inactive **`slot 1`** with a higher `serial`, and reboots straight into OpenWrt `25.12.6`.
   - Stock CTCC in **`slot 0`** remains completely intact as a fallback.

### Method 2: UART + TFTP RAM-Boot Installer

Use this path if you want to back up flash first or recover via serial console (`X1`, `115200 8N1`, interrupt U-Boot with `1`).

```text
# On U-Boot prompt (TFTP server at 192.168.1.100):
tftp 0x42000000 openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-phase4-initramfs.uImage
bootm 0x42000000
```

Once OpenWrt `initramfs` boots in RAM:
1. Back up `mtd0`–`mtd7` off-device and verify SHA-256 sums before writing.
2. Transfer `openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin` to `/tmp/` and install into `slot 1`:
   ```sh
   E1600_BACKUP_DIR=/tmp e1600-fwslot install \
     /tmp/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin \
     --slot 1 --replace-other-system
   reboot
   ```

> **Note**: Always use Load/Entry **`0x48008000`** (`phase4-initramfs.uImage`) for TFTP `bootm`. Loading at `0x40008000` collides with U-Boot DMA buffers.

---

## Upgrading OpenWrt

Use the same `squashfs-factory.bin` image for future in-place upgrades via **LuCI** (`System → Backup / Flash Firmware`) or CLI:

```sh
sysupgrade /tmp/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin
```

- `sysupgrade` updates **only the currently running OpenWrt slot** in place while keeping the stock fallback slot and all factory partitions untouched.
- **Back up your configuration first** (LuCI `Generate archive` or `sysupgrade -b /tmp/backup.tar.gz`), or place persistent packages/data on the untouched 47 MiB `userdata` partition (`mtd10`) via UBIFS `extroot`.

---

## Rollback, Trial Mode & Recovery

- **1-Command Rollback to Stock CTCC**:
  ```sh
  e1600-fwslot switch && reboot
  ```
  Bumps the stock slot's 4-byte `verhdr.serial` without touching its kernel or rootfs and reboots straight into stock CTCC.
- **Opt-In Trial Mode**:
  Create `/etc/e1600-trial-arm` (`touch /etc/e1600-trial-arm`) to arm the 600-second automatic rollback timer (`e1600-trial`); run `e1600-commit` (writes `/etc/e1600-accepted`) to disarm it and keep the current slot, or let the timer expire to automatically switch back to stock `slot 0`.
- **UART Recovery**:
  Because `Bootloader` (`mtd0`) is read-only and never overwritten, you can always interrupt U-Boot over UART (`115200 8N1`), TFTP-boot `phase4-initramfs.uImage`, and run `e1600-fwslot info` / `e1600-fwslot switch` / `e1600-fwslot install` to recover.

---

## Reproducible Build From Source

Keep the upstream submodules clean; all board changes live in `overlay/`, `overlay-25.12/`, `configs/`, and `scripts/`.

```sh
# 0. Clone with all upstream submodules
git clone --recurse-submodules <repo-url>
cd zte-e1600

# 1. Apply Linux 6.18 bridge, E2631 patches, and E1600 overlays onto upstream/openwrt-25.12
./scripts/apply-overlay-25.12.sh

# 2. Load the Phase 4 diffconfig and build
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
| `overlay/` | Base E1600 kernel patches, DTS, and `base-files` overlays | Yes |
| `overlay-25.12/` | Phase 3 & 4 `v25.12.6` overlays: bad-block-safe `042` patch, `zx279128s-slotpart.c`, `e1600-fwslot`, `e1600-mkfactory.mjs`, rebased `mt76` `001`–`004`, DTS, and `Makefile.e1600` | Yes |
| `configs/` | OpenWrt `.config` fragments (including `e1600-phase4-25.12.diffconfig`) and `verhdr` seed | Yes |
| `scripts/` | `apply-overlay-25.12.sh`, `verify-phase4-images.sh`, `verify-ramboot.sh`, `apply-overlay.sh` | Yes |
| `docs/` | Hardware findings, DTS analysis, porting reports, and security audit | Yes |
| `logs/` | Captured UART cold-boot, U-Boot probing, and OpenWrt validation logs | Yes |
| `plans/` | Milestone plans for Phase 1–4 | Yes |
| `LICENSE` / `NOTICE` | `GPL-2.0-only` license and upstream/third-party attribution notice | Yes |
| `out/` | Local build output directory containing compiled `.bin` and `.uImage` images | Ignored |
| `backups/` | Off-device `nanddump` flash backups (`mtd0`–`mtd7`) | Ignored |
| `materials/` | Vendor firmware dumps and conversion files | Ignored |

## Documentation

- [docs/findings/README.md](docs/findings/README.md) — Hardware summary, gotchas, index, and 4-phase roadmap
- [docs/findings/phase4-validation-report.md](docs/findings/phase4-validation-report.md) — Final Phase 4 release & live hardware validation report
- [docs/findings/phase4-dual-slot-blueprint.md](docs/findings/phase4-dual-slot-blueprint.md) — Dual-slot layout, bad-block map, `sysupgrade`, and trial/rollback design
- [docs/findings/phase3-validation-report.md](docs/findings/phase3-validation-report.md) — OpenWrt `v25.12.6` migration, ACP coherent DMA, and PPE/IDM offload benchmarks
- [docs/findings/phase2-validation-report.md](docs/findings/phase2-validation-report.md) — Initial read-only RAM-boot bring-up & verified backups
- [docs/findings/stock-firmware-security-audit.md](docs/findings/stock-firmware-security-audit.md) — Security audit of stock CTCC `slot0` firmware

---

## Credits, Attribution & License

This port would not exist without the upstream SoC, offload, and dual-slot work of the OpenWrt and Sanechips community:

- **[OpenWrt Project (`v25.12.6`)](https://github.com/openwrt/openwrt)** — Base OS, buildsystem, `mac80211`/`mt76` stack, and official `25.12.6` `arm_cortex-a9` package feeds (`GPL-2.0-only`).
- **[OpenWrt PR #25469 (`target/linux/sanechips`)](https://github.com/openwrt/openwrt/pull/25469)** by **Navid Ghahremani** and contributors (mirrored at **[Zlion-Y/openwrt-sanechips-mirror](https://github.com/Zlion-Y/openwrt-sanechips-mirror)**) — Core Linux `6.18` `ZX279128S` platform, SMP, clocks/reset, PL011 UART, SPI-NAND, GMAC/switch/MDIO, PCIe, and PL310 L2C read serialization.
- **[Zlion-Y/zte-e2631-openwrt](https://github.com/Zlion-Y/zte-e2631-openwrt)** by **Zlion-Y**, **Sheldon Qi** (`mt76` coherent MMIO sync optimization), and contributors — ACP coherent DMA (`zx279128s.c`), PPE + Wi-Fi IDM offload, JFFS2/Foresee/bad-block kernel patches (`029`/`030`/`031`/`033`/`036`/`039`), and the upstream basis for `e1600-fwslot`, `e1600-mkfactory.mjs`, `zx279128s-slotpart.c`, `platform.sh`, `e1600-netune`, and `e1600-trial`.
- **Sanechips / ZTE Community** — `cnjn` (`right.com.cn` thread-8486503, GEPHY PAUSE-frame findings), `zwzzrl` (`netdev_max_backlog` tuning), and `grayawa/ZTE-z50x-OpenWRT`.

**License**: This repository is licensed under the **GNU General Public License v2.0 only (`GPL-2.0-only`)** (see [LICENSE](LICENSE)). Board DTS files are dual-licensed `GPL-2.0-only OR BSD-2-Clause`. See [NOTICE](NOTICE) for full component provenance and third-party notices (including the non-executable 532-byte `configs/e1600-verhdr-seed.bin` interoperability header template).
