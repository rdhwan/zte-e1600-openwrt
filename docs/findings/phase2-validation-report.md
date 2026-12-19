# Phase 2 Live Hardware Validation & Flash Backup Report

**Date**: 2026-12-20  
**Hardware**: ZTE ZXHN E1600 (`71999E1600V9_200500`)  
**Image**: `openwrt-sanechips-generic-zte_zxhn-e1600-initramfs.uImage` (`7,277,298` B, SHA-256 `7747ca49f1002e6bcbf7e6b9b10da23b3a69f6d2d15a178cd17a8019c862ae68`, Linux `6.18.55`, soft-float ARMv7, Load/Entry `0x48008000`, 100% read-only MTD).  
**UART Log**: [logs/openwrt-initramfs-test.txt](../../logs/openwrt-initramfs-test.txt)

---

## 1. Off-Device Flash Backups (100% Verified)

All 8 contiguous MTD partitions (`134,217,728` B = exact 128 MiB) plus raw OOB backups of `Bootloader` and `tag` were dumped via `nanddump` from read-only `initramfs` and verified off-device on `192.168.1.100` (`C:\zte-e1600-backup`) with end-to-end router-vs-host SHA-256 verification:

| Partition | Flash Range | File | Size (Bytes) | Verification |
|---|---|---|---:|---|
| `mtd0` `Bootloader` | `0x00000000`–`0x00100000` | `mtd0_Bootloader.bin` | `1,048,576` | `SHA256 match: True` |
| `mtd0` `Bootloader` (OOB) | `0x00000000`–`0x00100000` | `mtd0_Bootloader_oob.bin` | `1,081,344` | `SHA256 match: True` (`8bc5e2a6...`) |
| `mtd1` `tag` | `0x00100000`–`0x00200000` | `mtd1_tag.bin` | `1,048,576` | `SHA256 match: True` |
| `mtd1` `tag` (OOB) | `0x00100000`–`0x00200000` | `mtd1_tag_oob.bin` | `1,081,344` | `SHA256 match: True` (`8a553797...`) |
| `mtd2` `wifi` | `0x00200000`–`0x00300000` | `mtd2_wifi.bin` | `1,048,576` | `SHA256 match: True` |
| `mtd3` `usercfg` | `0x00300000`–`0x00500000` | `mtd3_usercfg.bin` | `2,097,152` | `SHA256 match: True` |
| `mtd4` `defcfg` | `0x00500000`–`0x00700000` | `mtd4_defcfg.bin` | `2,097,152` | `SHA256 match: True` |
| `mtd5` `slot0` | `0x00700000`–`0x02300000` | `mtd5_slot0.bin` | `29,360,128` | `SHA256 match: True` (`107b130d...`) |
| `mtd6` `slot1` | `0x02300000`–`0x03f00000` | `mtd6_slot1.bin` | `29,360,128` | `SHA256 match: True` (`e0b19500...`) |
| `mtd7` `userdata` | `0x03f00000`–`0x08000000` | `mtd7_userdata.bin` | `68,157,440` | `SHA256 match: True` (`fc3529ff...`) |

> **RAM-boot `/tmp` note**: Because `uImage-ramboot` loads at `0x48008000`, `/tmp` (`tmpfs`) is `57.9 MiB`. Always stream partitions `>= 16 MiB` directly over SSH (`nanddump -q --bb=padbad /dev/mtdX`) instead of buffering in `/tmp` to avoid OOM.

---

## 2. Live Peripheral Validation Matrix

| Subsystem | Result | Live Evidence |
|---|---|---|
| **CPU / SMP / ABI** | **PASS** | Dual Cortex-A9 (`0x414fc091`), `1000 BogoMIPS`, `Features: half thumb fastmult edsp tls` (soft-float ARMv7 verified, Linux `6.18.55`). |
| **PL310 L2C Lock** | **PASS** | `L2C: serializing device reads with maintenance operations`, `L2C-310 cache controller enabled, 16 ways, 256 kB`. |
| **SPI-NAND (`FS35ND01G` `0xcd 0xea`)** | **PASS** | Patch `041` probed cleanly: `spi-nand spi0.0: FORESEE SPI NAND was found. 128 MiB, block size: 128 KiB, page size: 2048, OOB size: 64`, 8 read-only partitions created. |
| **Factory MACs (`tag@0x1e`)** | **PASS** | `lan1..lan3` / `br-lan` = `a8:02:db:a3:a3:84`, `wan` = `a8:02:db:a3:a3:85`. |
| **Ethernet Port Mapping** | **PASS (4/4)** | Case labels (left→right: **WAN, LAN 1, LAN 2, LAN 3**) match Linux interfaces 1:1 — `wan` (`gmac_port3`, PHY `0x0d`, 1 Gbps), `lan1` (`gmac_port2`, PHY `0x0c`, 1 Gbps), `lan2` (`gmac_port1`, PHY `0x0b`), `lan3` (`gmac_port0`, PHY `0x0a`). *(Note: check `lan2`/`lan3` 100 Mbps vs 1 Gbps PHY swing in Phase 3.)* |
| **Dual-PCIe `MT7915DAN` Wi-Fi** | **PASS** | Both `pcie0` (`0000:01:00.0`, `14c3:7915`) and `pcie1` (`0001:01:00.0`, `14c3:7916`, `mt7915e_hif`) linked at Gen1 x1, loaded WM+WA firmware cleanly. |
| **Factory Wi-Fi Calibration (`mtd2` `wifi`)** | **PASS (Key Discovery!)** | `mtd2` (`wifi`) contains a valid **JFFS2** filesystem (`123,555` non-`0xFF` bytes on later erase blocks; block 0 was clean) with `caldata` (`131,072` B, `15 79` magic, MediaTek template MAC `00:0c:43:26:46:44`). Extracting 3,584 B (`0xe00`) to `mt7915_eeprom_dbdc.bin` brought up both **2.4 GHz** (`2412`–`2472 MHz`) and **5 GHz** (`5180`–`5825 MHz`) radios cleanly. Fixed in `overlay/.../11-mt76-caldata` by adding `zte,zxhn-e1600`. |
| **USB** | **PASS** | Disabled (`status = "disabled"`), 0 probe errors. |
| **LEDs (`VD2`)** | **PASS** | `green:status` (`&gpio0 8`), `red:status` (`&gpio3 2`), active-low — cycled cleanly through OFF → Green → Red → Yellow → Green. |
| **Buttons (`gpio-keys-polled`)** | **PASS** | Top button fired `BUTTON=reset` (`&gpio1 4`), bottom button fired `BUTTON=wps` (`&gpio1 2`), both `pressed`/`released`. |

---

## 3. Automatic Wi-Fi Boot Validation (`f9c43595...`)

Rebuilt `openwrt-sanechips-generic-zte_zxhn-e1600-initramfs.uImage` (`7,278,026` B, SHA-256 `f9c4359528adbe80fc9565e1bec3c6b1e8fe3aedc8f9942d136936c1bbea3763`) with the `11-mt76-caldata` hotplug fix (`zte,zxhn-e1600`) was live-booted and confirmed **automatic** dual-band Wi-Fi bring-up without manual extraction:

| Radio | Derived MAC (`05-fix-wifi-mac`) | Capabilities |
|---|---|---|
| `phy0` (2.4 GHz) | `aa:02:db:a3:a3:86` | `HE20` (802.11ax) |
| `phy1` (5 GHz) | `aa:02:db:a3:a3:87` | `HE80` (802.11ax) |

## 4. Ready for Phase 3

All Phase 2 safety and hardware bring-up goals are complete. Next steps for Phase 3:
1. Migrate/audit `sanechips` + Linux `6.18.55` against OpenWrt `v25.12.6` and apply the `FS35ND01G` `strength/2` ECC fix before writable UBI.
2. Integrate `zte-e2631-openwrt` performance & offload stack (FFE/IDM/PPE hardware NAT offload `034`/`035`, `acp@a20000` coherent DMA, `lan2`/`lan3` GbE PHY swing check).
3. Design Phase 4 persistent dual-slot layout targeting `slot1` (`0x02300000`) while keeping stock `Bootloader` (`mtd0`), `tag` (`mtd1`), `wifi` (`mtd2`), and stock `slot0` untouched.
