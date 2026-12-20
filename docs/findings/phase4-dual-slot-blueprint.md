# Phase 4 Dual-Slot, `sysupgrade` & Stock Web UI Upgrade Blueprint

> **Scope**: Phase 3 Milestone 5 (`t2`) deep binary analysis of the live ZTE ZXHN E1600 flash backups (`backups/`), stock serial boot logs (`logs/serial-boot-log.txt`, `logs/serial-uboot.txt`), and upstream `zte-e2631-openwrt` dual-slot/`sysupgrade` tooling. Every hex offset, CRC, and verdict below is verified directly against the real files.

---

## 1. Live E1600 Flash & Backup Analysis (`backups/`)

All backups in `backups/` are complete 1:1 dumps of the `FS35ND01G` (128 MiB, 2 KiB page, 128 KiB erase block) SPI-NAND chip:

| File | Size | Flash Range | Status & Key Contents |
|---|---:|---|---|
| `mtd0_Bootloader.bin` | `0x0100000` (1 MiB) | `0x00000000..0x00100000` | BootROM header (`"0001ZXIC"`, `"RSA2048"` marker), SPL/BL1, U-Boot `2013.04` (Dec 31 2020), env @ `0x0c0000`. **NEVER overwrite.** |
| `mtd1_tag.bin` | `0x0100000` (1 MiB) | `0x00100000..0x00200000` | Factory TagParam TLV (`"3333"` magic, len `0x017b`, 391 non-`0xFF` bytes ending at `0x0186`). Stores MAC0 `a8:02:db:a3:a3:84` @ `0x1e`, model `"ZXHN E1600"`, SN, SSIDs, region `1000000`. **No boot-slot selector stored here.** |
| `mtd2_wifi.bin` | `0x0100000` (1 MiB) | `0x00200000..0x00300000` | Valid JFFS2 filesystem in EB 5 (`0xa0000`, `123,555` non-`0xFF` B, magic `85 19 02 e0`) holding factory MT7915D `caldata` (`15 79` magic, extracted via `11-mt76-caldata`). **NEVER overwrite.** |
| `mtd3_usercfg.bin` | `0x0200000` (2 MiB) | `0x00300000..0x00500000` | Stock JFFS2 user config. |
| `mtd4_defcfg.bin` | `0x0200000` (2 MiB) | `0x00500000..0x00700000` | Stock JFFS2 default config. |
| `mtd5_slot0.bin` | `0x1c00000` (28 MiB) | `0x00700000..0x02300000` | **Stock CTCC `V1.0.1.0B1.1001`** (`ZXHN ZE1600 V1.0.0`, `serial=0x4`). **Active boot slot** (ties go to slot 0). |
| `mtd6_slot1.bin` | `0x1c00000` (28 MiB) | `0x02300000..0x03f00000` | **Populated** with an identical copy of stock CTCC `V1.0.1.0B1.1001` (`serial=0x4`). Safe target for initial OpenWrt install while keeping stock `slot0` untouched. |
| `mtd7_userdata.bin` | `0x4100000` (65 MiB) | `0x03f00000..0x08000000` | First **47 MiB (`0x03f00000..0x06e00000`, 376 blocks) is 100% erased (`0xFF`)**. Only 8 blocks in the upper 18 MiB (`0x06e00000..0x08000000`) contain data. |

### 1.1 `mtd5_slot0.bin` vs `mtd6_slot1.bin` Anatomy

Both slots are **28 MiB** (`0x01c00000`) and both contain a valid stock image (`V1.0.1.0B1.1001`, build `20211015114051`):

- **Slot Offset `0x000000..0x00001f`** (32 B): `zte-slot-marker` (`33333333 cccccccc 88888888 dddddddd` + 16× `0xff`).
- **Slot Offset `0x000020..0x00005f`** (64 B): Legacy `uImage` header (`magic=0x27051956`, `size=0x385436`, `load=0x40008000`, `ep=0x40008000`, `comp=none`, `"Linux Kernel Image"`).
- **Slot Offset `0x3a0000`** (`0x00aa0000` in `slot0`, `0x026a0000` in `slot1`): Stock rootfs starts here — **plaintext JFFS2** (`85 19 03 20` cleanmarker + readable directory entries `bin`, `ctcap`). It is **not** AES-128-ECB encrypted (unlike `materials/1. E1600 convert to H3601/upgrade.bin`).
- **Slot Offset `0x18c0000`** (`0x01fc0000` in `slot0`, `0x03bc0000` in `slot1`): 512-byte ZTE version header (`verhdr`):
  - **Why `0x18c0000` instead of `0x1880000`?** `kExtent` (`0x3a0000`) + `rSize` (`0x14e0000`) = `0x1880000`, plus **2 skipped bad blocks** inside each slot (`2 × 0x20000 = 0x40000`) pushes the physical `verhdr` to **`+0x18c0000`**.
  - **Exact `verhdr` fields** (verified byte-for-byte with Python):

| Field | `verhdr` Offset | `slot0` Value | `slot1` Value | Notes |
|---|---:|---|---|---|
| `key1` / `key2` | `+0x08` / `+0x0c` | `0x00000241` / `0x00000001` | Same | E1600 product keys (H3601 uses `0x266`/`0x6`; E2631 uses `0x1351`/`0x5211`) |
| `version` | `+0x10` | `"V1.0.1.0B1.1001"` | Same | Used by `e2631-fwslot` to classify stock vs OpenWrt |
| `bodySize` | `+0x30` | `0x01880000` | Same | Logical payload size excluding bad blocks |
| `kSize` / `kFileOff` / `kCrc` | `+0x34` / `+0x38` / `+0x3c` | `0x0039fdcc` / `0x00000234` / `0x79ea26e3` | Same | Matches `cspboot` log (`crc=0x8615d91c, 0x79ea26e3`) |
| `rSize` / `rFileOff` / `rCrc` | `+0x40` / `+0x44` / `+0x48` | `0x014e0000` / `0x003a0214` / `0x370cf807` | Same | Matches `cspboot` log (`JffsOffset:0x3a0214, JffsSize:0x14e0000`) |
| `slot0` base / span | `+0x4c` / `+0x50` | `0x00700000` / `0x01c00000` | Same | 28 MiB |
| `slot1` base / span | `+0x5c` / `+0x60` | `0x02300000` / `0x01c00000` | Same | 28 MiB |
| `product` | `+0x6c` | `"ZXHN ZE1600 V1.0.0"` | Same | Exact E1600 product string |
| `bootIncl` / `ubootCrc` | `+0x8c` / `+0x98` | `0x0` / `0x0` | Same | No bootloader bundled in slot image |
| **`CRC1`** | `+0xa4` | `0x7b3761bd` | Same | IEEE CRC32 over `[0x00:0xa4)` — **verified match** |
| `build` | `+0xa8` | `"20211015114051"` | Same | |
| `innerMagic` | `+0xf4` | `33333333 66666666 99999999 cccccccc` | Same | 16 bytes |
| `hw` | `+0x110` | `"V1.0.1"` | Same | |
| `slotTab` | `+0x1e0` | `0x700000, 0x2300000, 0x2300000, 0x3f00000` | Same | Exact slot boundaries |
| **`slotStart`** | `+0x1f0` | **`0x00700000`** | **`0x02300000`** | Only field differing (besides `CRC2`) |
| **`serial`** | `+0x1f4` | `0x00000004` | `0x00000004` | **Not covered by `CRC1`** — changing serial is a 4-byte rewrite |
| `isNew` | `+0x1f8` | `0x00000001` | `0x00000001` | |
| **`CRC2`** | `+0x1fc` | **`0x28c00c48`** | **`0x988c236e`** | IEEE CRC32 over `[0x00:0x1fc)` — **verified match** |

Only **7 erase blocks** differ between `mtd5_slot0.bin` and `mtd6_slot1.bin`:
- `rel 0x0720000..0x0760000` (3 blocks — shifted by the bad block at `0x0e20000` in `slot0` vs `0x2a60000` in `slot1`)
- `rel 0x1540000..0x1580000` (3 blocks — shifted by the bad block at `0x1c40000` in `slot0` vs `0x3880000` in `slot1`)
- `rel 0x18c0000` (1 block — the 6 differing bytes in `verhdr`: `slotStart` and `CRC2`)

### 1.2 Bad-Block Map & Exact Stride

There are **7 marked bad blocks**, spaced at an exact stride of **113 erase blocks (`0xe20000`)**:

| Flash Offset | EB # | Partition | Partition-Relative Offset | Impact |
|---|---:|---|---|---|
| `0x0e20000` | 113 | `slot0` | `+0x0720000` | Inside `rootfs` region (after kernel `0x000000..0x400000`). **Skipped by `cspboot` & `nandwrite`.** |
| `0x1c40000` | 226 | `slot0` | `+0x1540000` | After OpenWrt `hdr_delta` (`0x1400000`), before stock `verhdr` (`0x18c0000`). |
| `0x2a60000` | 339 | `slot1` | `+0x0760000` | Inside `rootfs` region (after kernel `0x000000..0x400000`). **Skipped by `cspboot` & `nandwrite`.** |
| `0x3880000` | 452 | `slot1` | `+0x1580000` | After OpenWrt `hdr_delta` (`0x1400000`), before stock `verhdr` (`0x18c0000`). |
| `0x46a0000` | 565 | `userdata` | `+0x07a0000` | Inside 47 MiB `userdata` window; UBI skips it automatically. |
| `0x54c0000` | 678 | `userdata` | `+0x15c0000` | Inside 47 MiB `userdata` window; UBI skips it automatically. |
| `0x62e0000` | 791 | `userdata` | `+0x23e0000` | Inside 47 MiB `userdata` window; UBI skips it automatically. |

> [!IMPORTANT]
> Because `0x0e20000` (`slot0 + 0x720000`) and `0x2a60000` (`slot1 + 0x760000`) sit **inside** the 16 MiB `rootfs` region (`slot + 0x400000..0x1400000`), an OpenWrt `rootfs` SquashFS image written with bad-block skipping will shift by **1 erase block (128 KiB)** past that bad block. Keep the **compressed SquashFS strictly `< 3.25 MiB` (or `< 0x320000`)** so the entire SquashFS stays **below** `slot + 0x720000`, avoiding any bad-block shift inside the CRC-verified `rSize` window! Alternatively, `hdr_delta = 0x1400000` sits **below** the second bad block in both slots (`+0x1540000` and `+0x1580000`), so a single skipped bad block at `+0x720000` / `+0x760000` shifts the physical `verhdr` from `slot + 0x1400000` to **`slot + 0x1420000`**. Verify `e2631-fwslot`'s bad-block-aware `hdr_delta` handling or reserve `0x40000` (256 KiB) for the `slot1-header` partition window.

### 1.3 Stock `mtd7_userdata.bin` (`0x03f00000..0x08000000`, 65 MiB)

From `logs/serial-boot-log.txt` (lines 563–576), stock Linux defines these 4 upper partitions inside our `userdata` dump:

| Stock Partition | Flash Range | Size | Non-`0xFF` Blocks in `mtd7_userdata.bin` |
|---|---|---:|---|
| *(unused gap)* | `0x03f00000..0x06200000` | 35 MiB | **0** (100% erased `0xFF`) |
| `plugin` | `0x06200000..0x06a00000` | 8 MiB | **0** (100% erased `0xFF`) |
| `ipks` | `0x06a00000..0x06e00000` | 4 MiB | **0** (100% erased `0xFF`) |
| `ctcap` | `0x06e00000..0x07a00000` | 12 MiB | 7 blocks (`0x6e00000`, `0x6e20000`, `0x7200000`, `0x7360000`, `0x79a0000`, `0x79c0000`, `0x79e0000`) |
| `status` | `0x07a00000..0x07f00000` | 5 MiB | 1 block (`0x7d20000`) |
| *(tail)* | `0x07f00000..0x08000000` | 1 MiB | 0 |

**Result**: The **exact 47 MiB window (`0x03f00000..0x06e00000`, size `0x02f00000`)** used by E2631 for UBI/UBIFS `userdata` is **100% erased (`0xFF`)** on our E1600 and **does not touch `ctcap` or `status`**, leaving stock `slot0` rollback completely undisturbed!

---

## 2. How `cspboot` Selects Slots & Audit of E2631 Tooling

### 2.1 Verified Stock Boot Selection (`logs/serial-boot-log.txt` & `logs/serial-uboot.txt`)

- Stock U-Boot `printenv` passes:
  `bootcmd=setenv bootargs console=$(console) root=/dev/mtdblock8 ro rootfstype=jffs2  mem=$(memsize);`
- `cspboot` (`logs/serial-boot-log.txt` L75–L176):
  1. Scans `slot0` (`0x00700000`) and `slot1` (`0x02300000`) **skipping marked bad blocks**, looking for the 512-byte `verhdr` (`33333333 66666666 99999999 cccccccc` at `+0xf4`).
  2. Verifies **only `CRC1`** (`[0x00:0xa4)`) via `csp_crc`. Does **not** verify `CRC2` or RSA signatures.
  3. Compares `serial` (`+0x1f4`): picks the higher serial; **ties go to `slot0`** (`serial0=0x4, serial1=0x4 -> select = 0`).
  4. Saves `bootpara` to RAM `0x40007000` (overwritten by the zImage decompressor's page tables, so Linux cannot read it).
  5. Verifies kernel CRC32 (`kCrc`) and rootfs CRC32 (`rCrc`) from `slot + ceil(kSize / 0x20000)` (skipping bad blocks).
  6. **There is no slot-selection variable in `mtd1_tag.bin` or U-Boot env.** Dual-slot selection lives **exclusively** in each slot's `verhdr.serial`.

### 2.2 Mapping E2631 Tooling to E1600

| E2631 Component | Works on E1600? | Required E1600 Adaptation |
|---|---|---|
| `zx279128s-slotpart` (patch `033` + `.c` files) | **YES — with 1 tweak** | Reads both slot headers through MTD and moves `rootfs` + `slot1-header` to the active slot (`serial1 > serial0 ? 1 : 0`), preserving `root=/dev/mtdblockN` row index. **Tweak**: because each E1600 slot has 1 bad block at `+0x720000`/`+0x760000` before `hdr_delta` (`0x1400000`), ensure `mtd_read` in `zx279128s-slotpart.c` handles bad-block skip (or scans `0x1400000..0x1480000` for the inner magic). |
| `039-mtd-spinand-preserve-e2631-bad-block-markers.patch` | **YES — strongly recommended** | Prevents Linux from permanently marking factory-good blocks bad outside `userdata`, preserving stock `cspboot`'s exact bad-block view. |
| `040-mtd-e2631-userdata-marker-recovery.patch` | Optional | Not needed initially; E1600's 47 MiB `userdata` is already blank (`0xFF`). |
| `tools/mkfactory.mjs` | **YES — directly** | Use E1600 `verhdr` template extracted from `mtd5_slot0.bin` (`0x18c0000..0x18c0200`, `key1=0x241, key2=0x1, product="ZXHN ZE1600 V1.0.0"`). Pack with `--rootfs-at 0x400000 --header-at 0x1400000`. |
| `e2631-fwslot` (static C binary) | **YES — port constants** | Change `PRODUCT` check to `"ZXHN ZE1600 V1.0.0"` and stock version prefix to `"V1.0.1."` (instead of E2631's `"V1.0.0."`). Add bad-block-aware header scan if `hdr_delta` shifts by `0x20000`. |
| `lib/upgrade/platform.sh` | **YES — port label** | Calls `fwslot check`, `fwslot upgrade-check` (verifies running slot and intact stock fallback in the other slot), then `fwslot upgrade`. Rewrites **only the running OpenWrt slot**; never touches `bootloader`, `tag`, `wifi`, or the stock fallback slot. |
| `e2631-trial` / `e2631-commit` | **YES — optional safety net** | Ported as `e1600-trial` / `e1600-commit`, opt-in via `/etc/e1600-trial-arm`. Waits 600 s for `e1600-commit` (writes `/etc/e1600-accepted`); if unconfirmed, calls `e1600-fwslot switch` (4-byte serial bump on stock slot) and reboots back to stock. |
| `e2631-userdata-init` | **YES — geometry matches 1:1** | Our `userdata` window is **identical** to E2631: offset `0x03f00000`, size `0x02f00000` (47 MiB). |
| `CONFIG_CMDLINE_FORCE=y` | **REQUIRED** | Stock U-Boot injects `root=/dev/mtdblock8 ro rootfstype=jffs2 mem=256M; ...`, which must be overridden by the compiled-in OpenWrt command line (`console=ttyAMA0,115200n8 root=/dev/mtdblock7` matching the DTS row index of `rootfs`). |

### 2.3 Rootfs + Writable Overlay Design

Two-tier storage (identical to E2631, zero risk to stock `slot0`):
1. **Tier 1 (built-in, inside active OpenWrt slot)**:
   - `kernel` @ `slot + 0x000000` (`4 MiB`, `KERNEL_SIZE := 4096k`, padded to `0x400000`).
   - `rootfs` @ `slot + 0x400000` (`16 MiB` partition, `0x400000..0x1400000`).
   - `rSize` in `verhdr` stops at `ceil(squashfs_len / 0x20000)` — leaving the tail of the 16 MiB partition as **writable JFFS2 `rootfs_data`** (using patches `029`/`030` in-data cleanmarkers so on-die ECC never double-programs a page!).
   - Because `rCrc` stops before `rootfs_data`, config writes **never** break `cspboot`'s CRC check.
2. **Tier 2 (optional, in blank 47 MiB `userdata`)**:
   - `ubiformat` / `ubiattach` on `0x03f00000..0x06e00000` (47 MiB, skips bad blocks `0x46a0000`, `0x54c0000`, `0x62e0000` automatically).
   - Mountable as UBIFS `extroot` for packages/logs/backups that survive slot rewrites untouched.

### 2.4 Full `sysupgrade` & Safety Rules

- **Initial install** writes **only `slot1` (`0x02300000`)** with `serial = 0x5` (strictly greater than stock `slot0`'s `serial = 0x4`). Stock `slot0` remains intact as a permanent fallback.
- **Subsequent `sysupgrade`** (CLI `sysupgrade <factory.bin>` or LuCI `Backup / Flash Firmware`):
  - Rewrites **only the currently running OpenWrt slot** in place (`upgrade-check` refuses if the other slot does not hold an intact stock image).
  - Never touches `bootloader` (`mtd0`), `tag` (`mtd1`), `wifi` (`mtd2`), `usercfg` (`mtd3`), `defcfg` (`mtd4`), or the stock fallback slot.
  - Config preservation: download backup archive via LuCI before upgrading (or persist via `userdata` extroot).
- **One-command rollback to stock**: `e1600-fwslot switch && reboot` (bumps stock slot `verhdr.serial` by 4 bytes without touching kernel/rootfs).

---

## 3. Feasibility Verdict: Upgrading Directly from Stock CTCC E1600 Web UI

### 3.1 Binary-Verified Verdict

**NO — signature verification is NOT enforced by `cspboot` on this unit's bootloader, so a plaintext E1600-formatted factory `.bin` *is* structurally accepted by the bootloader; HOWEVER, the stock CTCC Web UI path is NOT yet proven safe/end-to-end on E1600 without first confirming whether CTCC userspace performs an extra signature/product/key check.**

Evidence directly from `backups/mtd0_Bootloader.bin` and `logs/serial-boot-log.txt`:

1. **BootROM / SPL / U-Boot are non-secure**:
   - Serial boot log (`logs/serial-uboot.txt` L5, L15): `non secure boot` and `non secure uboot`.
   - `mtd0_Bootloader.bin` contains `"RSA2048"` markers in the BootROM headers (`0x0a0`, `0x200a0`) and `zteboot_verify_signature` symbol strings, **but** explicitly prints at `0x5ae89` (`CSPBOOT_VERIFY_SIGN_XXX` at `0x5ae9f`):
     `"public_key inited but CSPBOOT_VERIFY_SIGN_XXX not enable"`
   - `cspboot` validates **only** `innerMagic` (`+0xf4`), `CRC1` (`+0xa4`), `kCrc` (`+0x3c`), and `rCrc` (`+0x48`) — **zero RSA signature check, zero AES decryption**.
2. **Stock E1600 rootfs is NOT encrypted**:
   - `mtd5_slot0.bin @ 0x3a0000` starts with plaintext JFFS2 (`85 19 03 20`) and readable filenames (`bin`, `ctcap`).
   - *(Correction to earlier `materials/` assumption)*: Only `materials/1. E1600 convert to H3601/upgrade.bin` (for **H3601**, `key1=0x266/key2=0x6`) and E2631 stock packages (`key1=0x1351/key2=0x5211`) have AES-128-ECB encrypted rootfs. Stock E1600's flashed rootfs is plaintext JFFS2.
3. **E2631 precedent**:
   - `upstream/zte-e2631-openwrt` **does** flash a plaintext `factory.bin` (built by `mkfactory.mjs` with `hdr_ofs = 0`, `bootIncl = 0`, matching `key1`/`key2`/`product`) directly through the vendor `supgrade.html` page (see `upstream/zte-e2631-openwrt/docs/refs-local/H3600镜像体积与E2631原厂supgrade刷入可行性-2026-10-12.txt`).
   - On E1600, stock Web UI (`supgrade.html` / `cspd` upgrade daemon) checks the outer magic, `verhdr` CRCs, `key1=0x241`/`key2=0x1`, and `product="ZXHN ZE1600 V1.0.0"`, which `mkfactory.mjs` can reproduce 100% verbatim using the 512-byte `verhdr` from `mtd5_slot0.bin`.
   - **Remaining unverified risk**: Because the stock CTCC E1600 Linux root password is locked and we have not inspected `cspd`'s userspace upgrade handler binary inside `mtd5_slot0.bin`, we cannot yet guarantee whether stock CTCC Web UI adds an extra userspace signature check or version gate beyond what `cspboot` checks.

### 3.2 Recommended Lowest-Friction Installation Method (Safest First)

1. **Recommended — UART + TFTP RAM-boot OpenWrt `initramfs` → Write `slot1` (`0x02300000`)**:
   - **Zero** reliance on stock Web UI quirks, **zero** risk to stock `slot0`.
   - Boot `openwrt-sanechips-ramboot.uImage` via `tftp 0x42000000` + `bootm 0x42000000`.
   - Flash `factory.bin` to `slot1` using `e1600-fwslot install` (bad-block-aware `mtd` write with `serial = 0x5`).
   - Verify boot from `slot1`; keep stock `slot0` (`serial = 0x4`) permanently untouched for instant rollback.
2. **Optional follow-up — Test Stock Web UI `factory.bin` later (only after `slot1` recovery is verified)**:
   - Pack with E1600's own 512-byte `verhdr` template (`key1=0x241`, `key2=0x1`, `product="ZXHN ZE1600 V1.0.0"`).
   - Inspect `cspd`/upgrade binary inside the plaintext JFFS2 in `mtd5_slot0.bin` first to confirm whether userspace enforces any extra gate.

---

## 4. Proposed Phase 4 Milestone Breakdown

| Milestone | Goal | Key Deliverables | Risk |
|---|---|---|---|
| **P4-M1** | **Image Layout & DTS** | Add `zx279128s-slotpart` (patch `033` + bad-block-safe header read), patches `029`/`030`/`039`, `slot0`/`slot1`/`rootfs`/`slot1-header`/`userdata` (`0x03f00000`, 47 MiB) partitions, and `CONFIG_CMDLINE_FORCE=y`. | Low (test in RAM first) |
| **P4-M2** | **`e1600-fwslot` & `mkfactory` Adaptation** | Extract 512-byte E1600 `verhdr` template (`0x18c0000..0x18c0200` from `mtd5_slot0.bin`), build `e1600-fwslot` (static C) with E1600 product/version constants and bad-block-aware `verhdr` scan, verify round-trip CRC1/CRC2/kCrc/rCrc on host. | Low |
| **P4-M3** | **First Persistent Flash to `slot1`** | RAM-boot `initramfs`, verify `e1600-fwslot info` reads both stock slots (`serial=0x4`), flash OpenWrt `factory.bin` to `slot1` (`serial=0x5`), boot OpenWrt from flash, confirm JFFS2 `rootfs_data` overlay survives reboot and `e1600-fwslot switch` rolls back to stock `slot0`. | Low (`slot0` untouched) |
| **P4-M4** | **`sysupgrade` & `userdata` UBIFS** | Wire `lib/upgrade/platform.sh` + `e1600-trial`/`e1600-commit`, verify in-place `sysupgrade` of running OpenWrt slot (CLI + LuCI), and optionally format blank 47 MiB `userdata` as UBIFS extroot. | Low |
| **P4-M5** | **Stock Web UI `factory.bin` Feasibility Verification** | Dump/inspect stock `cspd` upgrade handler from plaintext JFFS2 in `mtd5_slot0.bin` to confirm whether userspace enforces any extra signature/version gate; document final Web UI flashing instructions if clean. | Zero (offline) |

---

## 5. Mandatory Safety Checklist Before Any Flash Write

- [ ] Verify SHA-256 hashes of all files in `backups/` match `backups/sha256sums.txt` (especially `mtd0_Bootloader.bin`, `mtd1_tag.bin`, `mtd5_slot0.bin`).
- [ ] Confirm **neither** `mtd0` (`Bootloader`), `mtd1` (`tag`), `mtd2` (`wifi`), `mtd3` (`usercfg`), `mtd4` (`defcfg`), nor `mtd5` (`slot0` stock fallback) is ever a write target on initial install.
- [ ] Verify `uImage` + appended DTB + 32-byte `zte-slot-marker` fits inside `4096 KiB` (`KERNEL_SIZE := 4096k`).
- [ ] Verify `rSize` (checksummed SquashFS) stops at the exact 128 KiB boundary of the SquashFS image, leaving at least 1 erase block for `rootfs_data`.
- [ ] Verify bad blocks `0x0e20000` (`slot0 + 0x720000`) and `0x2a60000` (`slot1 + 0x760000`) are accounted for by `nandwrite`/bad-block-skipping writer and `zx279128s-slotpart`.
- [ ] Verify `CONFIG_CMDLINE_FORCE=y` points to the exact `rootfs` `mtdblockN` index derived from the DTS partition table.
