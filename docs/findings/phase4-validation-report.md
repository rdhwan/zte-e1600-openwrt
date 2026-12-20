# Phase 4 Validation Report — Persistent Dual-Slot OpenWrt `25.12.6`, `sysupgrade` & Stock Web UI Flashing

**Date**: 2026-12-20  
**Hardware**: ZTE ZXHN E1600 (`71999E1600V9_200500`)  
**Release / Kernel**: `OpenWrt 25.12.6` (`v25.12.6`, commit `64900e756efa667774214f9c6b17c113222e01f7`), `Linux 6.18.55`, SMP soft-float ARMv7  
**Verdict**: **ALL MILESTONES PASSED** — persistent dual-slot SPI-NAND boot, live `sysupgrade`, 1-command rollback to stock CTCC, and **direct 1-step Stock CTCC Web UI upgrade (zero UART / zero initramfs)** are all verified on live hardware.

---

## 1. Final Verified Artifacts (`out/`)

> Note: `out/` is an untracked local build output directory; exact filenames, sizes, and SHA-256 digests are recorded below for reproducible verification via `./scripts/verify-phase4-images.sh`.

| Artifact | Size | Load / Entry | SHA-256 |
|---|---:|---|---|
| `out/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin` | `20,972,052` bytes (`0x1400214`) | `0x40008000` | `1cab85c6f7d62999b8352d4a080e0c58e9c2ad77ab460fdab6a8f0dec502277e` |
| `out/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-phase4-initramfs.uImage` | `8,123,659` bytes | `0x48008000` | `da989804df4c1a9faa2d07045877f96bfb234d6f0d85dcbba83029cb537567f2` |

### Persistent Factory Image Breakdown

This single image serves **all three** flashing paths: initial `e1600-fwslot install`, in-place OpenWrt `sysupgrade` (CLI / LuCI), and direct **Stock CTCC Web UI** upload.

- **Flash Kernel**: `3.37 MiB`, Load/Entry `0x40008000` (unlocks full **256 MiB RAM**), `kCrc=0xdd41d83f`
- **SquashFS**: `4.88 MiB` (`0x4e0000`, `rCrc=0x8de44f1e`), leaving:
  - **`11.12 MiB` writable JFFS2 `rootfs_data` overlay** (`10.4 MiB` free after first boot)
  - **`47 MiB` untouched `userdata`** (`mtd10`)
- **ZTE `verhdr` Header**:
  - `product="ZXHN ZE1600 V1.0.0"`, `hw="V1.0.1"`, `version="OpenWrt-25.12.6"`
  - `key1=0x241`, `key2=0x1`, `bootIncl=0`
  - `CRC1=0xed0dd70c`, `CRC2=0xe46a0cd6`
- **Target Kernel `apk` Feed (`packages.adb`)**:
  - Vermagic: `6.18.55~91f53955b9edc8cd12cdc052f303f6b2`
  - 100% consistent across all **`142`** built `kmod-*.apk` packages.

---

## 2. Key Phase 4 Engineering Contributions

### 2.1 Bad-Block-Safe End-to-End NAND Stack

The E1600's `FS35ND01G` SPI-NAND contains factory-marked bad blocks inside both firmware slots (`0x0e20000` / `slot0 + 0x720000`, `0x1c40000` / `slot0 + 0x1540000`, `0x2a60000` / `slot1 + 0x760000`, `0x3880000` / `slot1 + 0x1580000`). Phase 4 makes every layer—partition parsing, block device reads, SquashFS splitting, JFFS2 cleanmarkers, and slot flashing—bad-block-safe:

- **[042-mtd-skip-bad-blocks-in-mtdblock-and-squashfs-split.patch](../../overlay-25.12/target/linux/sanechips/patches-6.18/042-mtd-skip-bad-blocks-in-mtdblock-and-squashfs-split.patch)**: Adds an O(1) logical→physical `bb_map` in `mtdblock.c` and bad-block-aware `rootfs_data` offset calculation in `mtdsplit_squashfs.c`.
- **[zx279128s-slotpart.c](../../overlay-25.12/target/linux/sanechips/files/drivers/mtd/parsers/zx279128s-slotpart.c)**: Bad-block-scanning slot partition parser with `-EUCLEAN` bitflip tolerance, read-only `wifi`, and dynamic `rootfs` + `slot1-header` offset adjustment.
- **Audited E2631 kernel patches** (copied by [apply-overlay-25.12.sh](../../scripts/apply-overlay-25.12.sh)):
  - `029` / `030`: Program-once in-data JFFS2 cleanmarkers (safe on on-die ECC SPI-NAND).
  - `033`: `zx279128s-slotpart` parser registration.
  - `039`: `zte,volatile-bad-block-range = <0x03f00000 0x02f00000>` preserving factory bad-block markers outside `userdata`.
- **`e1600-fwslot`** ([overlay-25.12/package/firmware/e1600-fwslot/](../../overlay-25.12/package/firmware/e1600-fwslot/)): Bad-block-skipping dual-slot manager implementing `logical_to_phys()`, pre-flight good-block check before erase, and bad-block-skipping `slot_verify()` (verified via a host unit test with simulated bad blocks).

### 2.2 Immutable Factory Partitions

The following partitions are strictly marked `read-only;` in [zx279128s-zte-zxhn-e1600.dts](../../overlay-25.12/target/linux/sanechips/dts/zx279128s-zte-zxhn-e1600.dts) (verified automatically by [verify-phase4-images.sh](../../scripts/verify-phase4-images.sh)):

- `Bootloader` (`mtd0`)
- `tag` (`mtd1`)
- `wifi` (`mtd2`)
- `usercfg` (`mtd3`)
- `defcfg` (`mtd4`)
- `slot1-header` (`mtd9` after `rootfs_data` split / `mtd8` pre-split)

### 2.3 Runtime Tuning & Upstream Feed Compatibility

- **`e1600-netune`**: Dual-core IRQ/RPS/XPS spreading, `ethtool -A <port> rx off tx off` + `gro on`, and RAM-aware `vm.min_free_kbytes` (keeps OpenWrt's default `16384 kB` on full 256 MiB flash boot; drops to `4096 kB` only during 128 MiB `ramboot`).
- **`99-e1600-tuning.conf`**: Sets `net.core.netdev_max_backlog = 4096`.
- **Baked runtime libraries** (in [e1600-phase4-25.12.diffconfig](../../configs/e1600-phase4-25.12.diffconfig)): `libatomic1` (`14.3.0-r5`) and `libstdcpp6` (`14.3.0-r5`) baked into SquashFS so official `25.12.6` `arm_cortex-a9` feed packages (such as `iperf3` and C++ apps) install and run out of the box.

---

## 3. Live Hardware Validation Results

All checks passed on the physical ZTE ZXHN E1600 (`71999E1600V9_200500`).

| Test Stage | Result | Verified On-Device Evidence |
|---|---|---|
| **First Non-Destructive Install (`slot 1`)** | **PASS** | `e1600-fwslot install` skipped pre-existing bad blocks `0x760000` and `0x1580000`, wrote `serial=5` (`header@0x1420000`), and left stock `slot 0` (`serial=4`) intact. |
| **Cold Boot from SPI-NAND** | **PASS** | Full **256 MiB RAM** (`248,312 kB` total, `149,400 kB` available, `vm.min_free_kbytes=16384`, `121.2 MiB` `/tmp`); `4.38→4.88 MiB` SquashFS mounted cleanly across bad block `0x2a60000`; JFFS2 `/overlay` persisted hostname `ZTE-E1600` across reboot without breaking `cspboot` `rCrc`; ACP coherent DMA (`0.03s`), IDM offload (`ring 0x4e040000`), dual-band Wi-Fi 6 (`phy0` `aa:02:db:a3:a3:86`, `phy1` `aa:02:db:a3:a3:87`), and 1 Gbps Ethernet (`lan2`, `wan`) all came up cleanly. |
| **Live OpenWrt `sysupgrade` (M4A)** | **PASS** | Upgraded `slot 1` in place (`serial 5 → 6`, `11.1M` `/overlay`, stock `slot 0` untouched at `serial=4`). `apk update && apk add iperf3` succeeded from official `25.12.6` feeds (**9,051 packages**, 0 errors, 0 OOM). |
| **Router Throughput (`iperf3` on `lan2`)** | **PASS** | Router-generated `iperf3` over `lan2` measured **`459 Mbps` TX (0 retransmits)** / **`587 Mbps` RX (peak `605 Mbps`)**. |
| **1-Command Rollback to Stock CTCC** | **PASS** | `e1600-fwslot switch && reboot` bumped stock `slot 0` to `serial=7` and booted stock CTCC `V1.0.1.0B1.1001` cleanly. |
| **Direct Stock CTCC Web UI Upgrade** | **PASS** | Uploading `openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-squashfs-factory.bin` directly in the Stock CTCC Web UI succeeded natively: `/bin/fw_flashing` skipped bad blocks, wrote inactive `slot 1` at `header@0x1420000` with **`serial=8`**, and rebooted straight into OpenWrt `25.12.6` while keeping stock `slot 0` at `serial=7` intact! |

---

## 4. Verification Summary

- `./scripts/verify-phase4-images.sh` checks:
  - Outer/inner magic, `CRC1`/`CRC2`, `kCrc`/`rCrc`, `key1`/`key2`, `product`, `hw`, `slotTab`, `bootIncl=0`, and `rootfs_data` free space (`>= 8 MiB`).
  - Flash `uImage` Load/Entry `0x40008000` and RAM-boot `uImage` Load/Entry `0x48008000`.
  - Embedded FDT invariants (`read-only` critical partitions, `zte,zx279128s-slotpart`, `zte,volatile-bad-block-range = <0x3f00000 0x2f00000>`, `usb@9100000` disabled, `zte,l2c-io-read-lock`, ACP `dma-coherent` scoping strictly on `pcie0`/`pcie1`/`idm`, `zx279128s_acp_init` symbol in `vmlinux`).
  - Pure soft-float ARMv7 ELF attributes (`readelf -A`) on `busybox`, `nanddump`, `e1600-fwslot`, and `ethtool`.
  - Single consistent kernel vermagic (`6.18.55~91f53955b9edc8cd12cdc052f303f6b2`) in `packages.adb`.
