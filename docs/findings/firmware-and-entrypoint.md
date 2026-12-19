# Local Firmware Dissection & OpenWrt Entry Point

This document summarizes the byte-level anatomy of the local firmware archive in `materials/1. E1600 convert to H3601/` (**Verified (Local Firmware)**) and explains how it serves as a practical entry point for booting and flashing OpenWrt (**Verified (Upstream/Community Code)**).

---

## 1. Complete Inventory & Anatomy of `materials/1. E1600 convert to H3601/`

### 1.1 `mtd1.bin` — Bootloader (`1,048,576` B / 1 MiB)
- **Stage Layout**:
  - `0x000000..0x000800`: 2 KiB BootROM header (`0x10`: `"128s"`, `0x14`: `0x00006000` LE = 24 KiB SPL size).
  - `0x000800..0x020000`: **BL1 / SPL** (ARM vector table targeting IRAM `0x00200800`); initializes CRPM, DDR, serial (`BTL#`), SPI-NOR/SPI-NAND (`non secure uboot`).
  - `0x020000..0x020800`: 2 KiB U-Boot stage header.
  - `0x020800..0x074f00`: **U-Boot 2013.04** (`Apr 02 2022 - 22:25:44`), built with `arm-buildroot-linux-uclibcgnueabi-gcc (Buildroot 2015.08.1-svn1486)`.
  - `0x075800..0x076900`: ZTE bootloader version footer (`aa aa aa aa 55 55 55 55 44 44 44 44 99 99 99 99`, `"V1.0.0"`, `"2022-04-02 22:46:13"`, size `0x00055040`).
  - `0x0c0000..0x0e0000`: **128 KiB U-Boot Environment** (CRC32 `0x4be4f97a` verified).
- **Active U-Boot Environment (`0x0c0000`)**:
  - `baudrate=115200`, `console=ttyAMA0,115200n8`, `bootdelay=3`
  - `memsize=256M`, `loadaddr=0x42000000`
  - `bootcmd=setenv bootargs console=$(console) root=/dev/mtdblock8 ro rootfstype=jffs2  mem=$(memsize);`
  - `ipaddr=192.168.1.1`, `serverip=192.168.1.100`, `gatewayip=192.168.1.1`, `netmask=255.255.255.0`
  - `ethact=eth0`, `ethaddr=00:41:71:00:00:50`
  - `versioninfo=U-Boot V1.0.0 20220402224622 0x700000 0x0 0xaf 0xa3`
- **`cspboot` & Registered U-Boot Command Table** (extracted from `cmd_tbl_t` at text base `0x47f00000`):
  - **Available**: `bdinfo`, `boot`, `bootd`, `bootk`, `bootm`, `bootz`, `coninfo`, `cspboot`, `cspstart`, `dhcp`, `echo`, `fdt`, `go`, `gpiotest`, `help` (`?`), `i2c`, `itest`, `mt`, `ping`, `printenv`, `reset`, `run`, `saveenv`, `setenv`, `sleep`, `tftp`, `upgrade`, `version`, `watchdog`, `xmodem`.
  - **Not compiled in**: `tftpput` (`tftp` is download-only: `"TFTP from server"`), interactive `nand` CLI (`nand read`/`nand dump`/`nand write`), and `md` (memory display). *(Run `help` on your live stock E1600 U-Boot prompt to confirm whether factory E1600 U-Boot exposes any additional commands.)*
  - Dual-image selection (`kernel1`/`kernel2`) and bootmode password check (`*** Please input bootmode password: ***`).

### 1.2 `mtd2.bin` – `mtd5.bin` — Factory & Config Partitions
- **`mtd2.bin` (`tag`, 1 MiB)**:
  - Non-`0xFF` only in `0x000..0x400` (1,024 B).
  - Magic `33 33 33 33 5a 03 00 00` (`"3333"`, length `0x35a`), formatted as a variable-layout TagParam TLV stream: version `V9.1.0`, region/product code `1032002000`, ASCII TLV `0x1004` (`"hlbLM5w934YYqRgRPN2ke5r^kbNsUjk1"`, 32 B) at `0x1e..0x3d`, ASCII OUI `"F4F647"` at `0x00b8`, 6-byte binary MAC0..MAC7 (`f4:f6:47:cd:d2:c1`..`c8`, TLV tags `0x0100`..`0x0107`) starting at **`0x00d0`** (unlike H3600/E2631, which hardcode `0x1e`), serial/PIN, and default SSIDs (`CDZTech.Com_2.4G_1..4`, `CDZTech.Com_5G_1..4`).
- **`mtd3.bin` (`wifi`, 1 MiB)**:
  - Entire 1 MiB is non-`0xFF` with ~81% 64 KiB block similarity (`5e c0 89 ff be ef e8 dd ...`), characteristic of an erased (`0xFF`) NAND partition read with a hardware LFSR scrambler/ECC mismatch. Even though this dump appears empty/scrambled, `mtd3` is designated `wifi` in the kernel MTD table and **must be backed up from the live E1600**.
- **`mtd4.bin` (`usercfg`, 2 MiB)**:
  - Little-endian **JFFS2** (`0x1985` magic) containing `/db_user_cfg.xml`, `/db_backup_cfg.xml`, `/logconf`, etc. (XML files use ZTE's `01 02 03 04` encrypted/compressed container).
- **`mtd5.bin` (`defcfg`, 2 MiB)**:
  - Little-endian **JFFS2** (`0x1985` magic) containing `/current_region` (`current : 1032002000`) and `/db_default_auto_cfg.xml`.

### 1.3 `upgrade.bin` & `upgrade-brazil.bin` — Firmware Images
| Region | `upgrade.bin` (`V9.1.0P2_VN2`) | `upgrade-brazil.bin` (`V9.1.0P3_ZT360`) | Notes |
|---|---|---|---|
| **Total Size** | `23,200,276` B (`0x1620214`) | `20,447,764` B (`0x1380214`) | `0x214` ZTE outer header (`hdr_ofs = 0`) + payload |
| **ZTE Outer Header + `verhdr`** | `0x000000..0x000214` (532 B) | `0x000000..0x000214` (532 B) | `0x14` prefix (`99999999 44444444 55555555 aaaaaaaa`, `hdr_ofs = 0`) + `0x200` `verhdr` (`33333333 66666666 99999999 cccccccc` at `0x108` = `verhdr + 0xf4`, model `"ZXHN H3601 V9.1"`) |
| **Slot Marker (`zte-slot-marker`)** | `0x000214..0x000234` (32 B) | `0x000214..0x000234` (32 B) | `33333333 cccccccc 88888888 dddddddd` + 16× `0xff` at payload start |
| **`uImage` Header** | `0x000234..0x000274` (64 B) | `0x000234..0x000274` (64 B) | `load=0x40008000`, `ep=0x40008000`, `comp=none`, ARM Linux Kernel |
| **`zImage` (gzipped)** | `0x000274..0x00352264` | `0x000274..0x0035047c` | `gzip` stream at `zImage+0x65a8` (`file+0x681c`) |
| **Appended DTB** | `0x00352264..0x00353bea` (`0x1986` B) | `0x0035047c..0x00351e02` (`0x1986` B) | Identical FDT (`d5611520...`) |
| **Encrypted Rootfs** | `0x00360214..0x01620214` (`0x012c0000` B) | `0x00360214..0x01380214` (`0x01020000` B) | **AES-128-ECB encrypted** (cannot extract SquashFS/modules without key) |

- **Kernel (`vmlinux-vn2.bin` / `vmlinux-brazil.bin`)**: Linux `4.1.25` (GCC `4.9.3`), `# CONFIG_VFP is not set`, `CONFIG_ARM_APPENDED_DTB=y`, `CONFIG_MTD_NAND_ZTE_SPIFC=y`, `CONFIG_CMDLINE="mem=256M console=ttyAMA0,115200n8 root=/dev/mtdblock8 ro rootfstype=jffs2"`.
- **Exact MTD Partition Table (`vmlinux-vn2.bin` @ `0x4a7738`)**:
  - `mtd0`: `Whole flash` (`0x00000000`, 128 MiB)
  - `mtd1`: `Bootloader` (`0x00000000`, 1 MiB)
  - `mtd2`: `tag` (`0x00100000`, 1 MiB)
  - `mtd3`: `wifi` (`0x00200000`, 1 MiB)
  - `mtd4`: `usercfg` (`0x00300000`, 2 MiB)
  - `mtd5`: `defcfg` (`0x00500000`, 2 MiB)
  - `mtd6`: `kernel1` (`0x00700000`, 25 MiB)
  - `mtd7`: `kernel2` (`0x02000000`, 25 MiB)
  - `mtd8`: `rootfs` (dynamic active SquashFS)

---

## 2. How These Materials Serve as an OpenWrt Entry Point

### Path A (Recommended for Development — **Verified on Live E1600**): Non-Destructive U-Boot TFTP RAM Boot
- **Keep stock E1600 `mtd1` (`Bootloader`) untouched!** Live probing ([logs/serial-uboot.txt](../../logs/serial-uboot.txt), [logs/uboot-tftp-test.txt](../../logs/uboot-tftp-test.txt)) confirmed stock E1600 U-Boot (`2013.04`, Dec 31 2020, interrupt `1`, password `5cE080@fyBD`) is **strictly superior** to `materials/mtd1.bin`: it exposes `tftp`, `bootm`, `bootz`, `nand`, `cspnand`, `md`, `mw`, `mii`, `mtddebug`, `gpiotest`, and `ping`.
- **Verified Live Hardware Deltas vs `materials/`**:
  - Live E1600 uses **28 MiB dual-slot** (`slot0` @ `0x00700000`, `slot1` @ **`0x02300000`** — matching E2631, NOT `materials/upgrade.bin`'s `0x2000000`).
  - Live `mtd2` (`tag`) stores factory MAC0 (`a8:02:db:a3:a3:84`) at **`0x1e`** (matching H3600/E2631, NOT `materials/mtd2.bin`'s `0x00d0`).
  - Live `mtd3` (`wifi`) is erased (`0xFF`); `MT7915DAN` uses on-chip eFuse (`eeFlashId=7915`).
  - Stock Linux `ZE1600 login:` root password is locked; full off-device flash backup (`mtd0`–`mtd7`) will be pulled via **Method 2 (read-only RAM-boot OpenWrt `initramfs` + `nanddump`)** over Ethernet to the Windows PC TFTP/host (`192.168.1.100`).
- **Critical Address Rule (`0x42000000` TFTP -> `0x48008000` `bootm`)**:
  - PR #25469's `Build/uImage-ramboot` packs a legacy `uImage` with load/entry **`0x48008000`** (**Verified (Upstream/Community Code)**).
  - Load the image via TFTP to U-Boot's default `loadaddr=0x42000000` (`tftp 0x42000000 <image>` && `bootm 0x42000000`), which sits safely above U-Boot's active Ethernet DMA ring buffers (`0x41000000` / `0x41800000`) and lets `bootm` relocate the payload to `0x48008000` without in-place 64-byte header overlap. Do **not** use `0x40008000` for TFTP RAM boot.

### Path B (Persistent Flash): `cspboot` Dual-Slot (`kernel1` / `kernel2`)
- `cspboot` selects between `kernel1` and `kernel2` using (**Verified (Upstream/Community Code)**):
  1. A **32-byte slot marker** (`zte-slot-marker`: `33333333 cccccccc 88888888 dddddddd` + 16x `0xff`) prepended to the `uImage`.
  2. A **512-byte slot trailer/version header** (`33333333 66666666 99999999 cccccccc` at `+0xf4`) with valid CRCs and a serial number `>=` the other slot.
- `grayawa/ZTE-z50x-OpenWRT` and `Zlion-Y/zte-e2631-openwrt` demonstrate keeping stock firmware in `slot0` (`kernel1`) while flashing OpenWrt into `slot1` (`kernel2`), preserving a fallback path.

### Path C (Web UI / `supgrade.html`): `tools/mkfactory.mjs`
- `materials/upgrade.bin` and `Zlion-Y/zte-e2631-openwrt`'s `tools/mkfactory.mjs` share the **exact same outer container** (**Verified (Local Firmware)** & **Verified (Upstream/Community Code)**):
  - 16-byte magic `99999999 44444444 55555555 aaaaaaaa`, 4-byte `hdr_ofs`, 512-byte `verhdr`, followed by payload.
  - **Key Difference**: **Both** `materials/upgrade.bin` (`upgrade-brazil.bin`) and `mkfactory.mjs` set `hdr_ofs = 0` (`0x214` payload start, with the 32-byte `zte-slot-marker` at `0x214..0x233` immediately preceding `uImage` at `0x234`). The actual difference is that `materials/upgrade.bin` AES-128-ECB encrypts its rootfs (decrypted by the vendor kernel's MTD read path), whereas `mkfactory.mjs` stores OpenWrt's SquashFS **in the clear** because `cspboot` does not decrypt the rootfs.

---

## 3. Dumping Flash Images (U-Boot Limitation & 3 Working Methods)

Because `mtd1.bin` U-Boot omits `tftpput`, `nand read`, and `md` (**Verified (Local Firmware)**), you **cannot** upload/dump SPI-NAND partitions directly from the U-Boot prompt via TFTP. Use one of the three working methods below instead:

### Method 1: Dump from Stock Linux over UART / Telnet
If stock Linux exposes a root shell over UART (or via Telnet), BusyBox `tftp -p` or `nc` works from userspace:

```sh
cat /proc/mtd

# Dump small critical partitions (mtd1..mtd5 = 7 MiB total) via TFTP upload
for i in 1 2 3 4 5; do
  dd if=/dev/mtd$i of=/tmp/mtd${i}.bin bs=65536
  tftp -p -l /tmp/mtd${i}.bin -r mtd${i}.bin 192.168.1.100
  rm -f /tmp/mtd${i}.bin
done
```

For large partitions (`mtd6`/`mtd7` = 25 MiB each, or `mtd0` = 128 MiB), stream directly over `nc` so `/tmp` RAM does not overflow:

```sh
# On host PC (192.168.1.100):
nc -l -p 9000 > mtd0_full.bin

# On router:
dd if=/dev/mtd0 bs=65536 | nc 192.168.1.100 9000
```

> **Note**: Stock Linux is also where you should capture `/proc/zte/ledkey_m/`, `dmesg`, and `lspci` (see [openwrt-porting-feasibility.md](openwrt-porting-feasibility.md#4-on-device-recon-command-sheet)).

### Method 2: Non-Destructive TFTP RAM-Boot of OpenWrt `initramfs` (`uImage-ramboot`)
If stock E1600 Linux locks out UART/Telnet login, use U-Boot's `tftp` + `bootm` to boot an OpenWrt `sanechips` `uImage-ramboot` image **purely in RAM** (0 bytes written to flash):

```text
setenv ipaddr 192.168.1.1
setenv serverip 192.168.1.100
tftp 0x42000000 openwrt-sanechips-ramboot.uImage
bootm 0x42000000
```

Once the RAM-resident OpenWrt shell boots on UART (with USB disabled and `spi-mem` SPI-NAND enabled), dump `/dev/mtd0`–`/dev/mtd7` over Ethernet via `scp`, `tftp -p`, or `nc`. Power-cycling returns cleanly to stock firmware.

### Method 3: External SPI-NAND Programmer (Offline 1:1 Backup)
Reading the SPI-NAND chip directly with a hardware programmer (e.g., XGecu T48/T56 or CH341A with a WSON-8/SOP-8 adapter) captures a complete raw backup including OOB/ECC bytes and provides guaranteed unbrick recovery before ever modifying `mtd1` (`Bootloader`).

---

## 4. Mandatory Pre-Flash Backup & Brick-Recovery Checklist

1. **Dump `mtd0`–`mtd5` Off-Device First**:
   - Before writing anything to flash, back up `mtd0` (Whole flash, if feasible), `mtd1` (`Bootloader`), **`mtd2` (`tag`)**, **`mtd3` (`wifi`)**, `mtd4` (`usercfg`), and `mtd5` (`defcfg`).
   - Losing `mtd2` (`tag`) erases the unit's unique MAC addresses, serial, PIN, and region code. Losing `mtd3` (`wifi`) can break wireless calibration if the unit relies on JFFS2 `/caldata` instead of eFuse.
2. **Never Overwrite `mtd1` (`Bootloader`) Without a Recovery Plan**:
   - `mtd1` contains the BootROM `"128s"` header, BL1/SPL DDR init, and U-Boot. Corrupting `mtd1` requires an external SPI-NAND programmer (desoldering or WSON-8/SOP-8 clip) to recover.
3. **Always Test via TFTP `uImage-ramboot` (`0x48008000`) Before Flashing**:
   - Validate Ethernet, SPI-NAND detection, PCIe/Wi-Fi, and GPIOs in RAM first.

### Failure & Backup Recovery Matrix

| Failure Scenario | Risk Level | Restorable? | Recovery Procedure |
|---|---|---|---|
| **TFTP RAM-boot (`uImage-ramboot`) hangs/panics** | **Zero** | **Instant (no restore needed)** | 0 bytes written to flash; power-cycle to return straight to stock firmware. |
| **OpenWrt flashed to `kernel2` (`mtd7`) / `kernel1` (`mtd6`) fails to boot** | **Low** | **Yes (UART + TFTP)** | While `mtd1` (U-Boot) is alive: run `upgrade version` with stock `upgrade.bin`, or TFTP RAM-boot an OpenWrt `initramfs` (`tftp 0x42000000` -> `bootm 0x42000000`) and flash your backed-up `mtd6.bin`/`mtd7.bin` from Linux (`mtd write` / `nandwrite`). |
| **`mtd2` (`tag`), `mtd3` (`wifi`), `mtd4`, or `mtd5` corrupted** | **Medium** | **Yes — if backed up first** | TFTP RAM-boot an OpenWrt `initramfs` (with those partitions writable) and restore your off-device `mtd2.bin`–`mtd5.bin` dumps. Without backups, unique MAC/serial/PIN (`mtd2`) and per-unit RF calibration (`mtd3`) are lost. |
| **`mtd1` (`Bootloader` / SPL / U-Boot) corrupted** | **High (Hard brick)** | **Hardware programmer only** | UART/TFTP will not run. Flash your `mtd1.bin` (or full `mtd0.bin`) backup directly to the SPI-NAND chip using an external programmer (e.g., XGecu T48/T56 or CH341A + WSON-8/SOP-8 adapter). |

> **Golden Rule**: Leave `mtd1` (`Bootloader`) completely untouched if stock E1600 U-Boot already supports `tftp` + `bootm`, test every change in RAM first, and target the secondary slot (`kernel2` / `mtd7`) on your first persistent flash so `kernel1` remains a known-good fallback.
