# ZTE E1600 Pre-Build Verification Checklist

Complete these checks on your **physical ZTE E1600** (and host build machine) **before** authoring the final board DTS (`zx279128s-zte-zxhn-e1600.dts`) or compiling your first OpenWrt image.

> [!CAUTION]
> - Connect **TX, RX, and GND only** on the 3.3V UART header — **never connect VCC**.
> - Do **not** overwrite `mtd1` (`Bootloader`), `mtd2` (`tag`), or `mtd3` (`wifi`) until you have verified, off-device backups.

---

## 1. Visual / PCB Hardware Inspection (With Case Open)

Board PCB silkscreen: **`71999E1600V9_200500`** (verified visually + UART logs in [logs/serial-boot-log.txt](../../logs/serial-boot-log.txt), [logs/serial-uboot.txt](../../logs/serial-uboot.txt), [logs/uboot-probing.txt](../../logs/uboot-probing.txt)).

- [x] **SoC silkscreen**: **`ZXIC ZX279128R`** (reports `ZX279128S@A9,1000MHZ`, `414fc091`, dual-core SMP, 256 KiB L2C-310 — identical to ZTE E2631).
- [x] **DDR3 RAM chip**: **`ZENTEL A3T2GF40CBF`** (2 Gbit, 128M × 16 DDR3/DDR3L = **256 MiB**, confirmed in U-Boot `DRAM: 256 MiB` and Linux `0x40000000`, size `0x10000000`).
- [x] **SPI-NAND chip**: **`FORESEE FS35ND01G`** (`FS35ND01G-S1Y2QWFI100`, 8-pin WSON-8, **128 MiB**, 3.3V, 128 KiB erase / 2 KiB page / 64 B OOB, **JEDEC ID `0xcd 0xea`** — verify support in Linux 6.18 `drivers/mtd/nand/spi/foresee.c` before building).
- [x] **Wi-Fi IC(s)**: **`MEDIATEK MT7915DAN`** + **`MT7975DN`** (AX1800 DBDC 2×2; **dual-PCIe HIF2**: `14c3:7915` on `pcie0` + `14c3:7916` on `pcie1`, on-chip eFuse `efuse=10000012` / `eeFlashId=7915`).
- [x] **Ethernet PHY / Switch**: **4× GbE ports** (3 white LAN + 1 grey WAN) wired directly through two `LG2P109RN2` magnetics to the SoC's **4× internal GEPHYs** (`0x0A`–`0x0D`, OUI `0x212E54`, Model `0x03`, Rev `0x01`, no external `ZX5201`). Stock switch maps `port 3` = WAN (`sw_wan_port=3`), `ports 0..2` = LAN.
- [x] **USB port**: Confirmed **unpopulated** (`X3` is an unpopulated USB 2.0 footprint; keep USB **disabled** in DTS).
- [x] **LEDs, Buttons & UART Header**:
  - **UART Header**: **`X1`** (4-pin header next to DC jack / `MR2`, Pin 1 square pad at bottom; `115200 8N1`).
  - **LED (`VD2`)**: 1 dual-color Red+Green (Yellow when both on) active-low LED (`0` = ON, `1` = OFF) — **GPIO 50 (`&gpio3 2`) = Red**, **GPIO 8 (`&gpio0 8`) = Green**.
  - **Buttons (active-low combo component)**: **GPIO 20 (`&gpio1 4`) = Reset** (top), **GPIO 18 (`&gpio1 2`) = WPS/Mesh** (bottom).

---

## 2. UART Bootloader (U-Boot) Verification

Connected via `X1` (`115200 8N1`), interrupted with `1` and stock bootmode password **`5cE080@fyBD`**:

- [x] **Capture full cold-boot UART log**: Saved in [logs/serial-boot-log.txt](../../logs/serial-boot-log.txt) (3,133 lines).
- [x] **Check U-Boot version & commands**: Saved in [logs/serial-uboot.txt](../../logs/serial-uboot.txt).
  - Stock U-Boot is **`U-Boot 2013.04 (Dec 31 2020 - 16:34:07)`** — strictly richer than `materials/mtd1.bin` (**leave stock `mtd1` untouched!**).
- [x] **Verify `tftp` + `bootm` exist**: Confirmed (`tftp`, `bootm`, `bootz`, `nand`, `cspnand`, `md`, `mw`, `mii`, `mtddebug`, `gpiotest`, `watchdog`, `ping` all present!).
- [x] **Verify U-Boot Ethernet / TFTP link**: Confirmed in [logs/uboot-tftp-test.txt](../../logs/uboot-tftp-test.txt) (`PHY 0x0C` = `mac 2` 1000M FDX, `ping 192.168.1.100` alive, `tftp 0x42000000 test.txt` transferred 26 B OK).

---

## 3. Stock Linux / On-Device Data Collection (Required for Board DTS)

Collected from cold-boot log ([logs/serial-boot-log.txt](../../logs/serial-boot-log.txt)) and U-Boot `nand read`/`md`/`mii`/`gpiotest` probing ([logs/uboot-probing.txt](../../logs/uboot-probing.txt)):

### 3.1 CPU, RAM & Kernel Cmdline
- [x] Confirmed `ZX279128S` (`414fc091`, dual-core Cortex-A9 @ 1 GHz, 256 MiB RAM, stock cmdline `console=ttyAMA0,115200n8 root=/dev/mtdblock8 ro rootfstype=jffs2 mem=256M; ...`).

### 3.2 Exact SPI-NAND JEDEC ID & MTD Partition Table (**Critical — Prevents Flash Corruption**)
- [x] Verified exact live SPI-NAND ID (**`0xcd 0xea`**, `FS35ND01G-S1Y2QWFI100`) and live MTD layout from kernel boot log:
  - `mtd0`: `0x00000000`–`0x08000000` (`Whole flash`, 128 MiB)
  - `mtd1`: `0x00000000`–`0x00100000` (`Bootloader`, 1 MiB)
  - `mtd2`: `0x00100000`–`0x00200000` (`tag`, 1 MiB)
  - `mtd3`: `0x00200000`–`0x00300000` (`wifi`, 1 MiB)
  - `mtd4`: `0x00300000`–`0x00500000` (`usercfg`, 2 MiB)
  - `mtd5`: `0x00500000`–`0x00700000` (`defcfg`, 2 MiB)
  - **`kernel1` (Slot 0)**: **`0x00700000`–`0x02300000`** (**28 MiB**, header @ `0x01fc0000`)
  - **`kernel2` (Slot 1)**: **`0x02300000`–`0x03f00000`** (**28 MiB**, header @ `0x03bc0000`)
  - *(Matches **ZTE E2631** 28 MiB dual-slot geometry — NOT `0x2000000` from `materials/upgrade.bin`!)*
  - *(7 marked bad blocks at multiples of block 113: `0xe20000`, `0x1c40000`, `0x2a60000`, `0x3880000`, `0x46a0000`, `0x54c0000`, `0x62e0000`.)*

### 3.3 `mtd2` (`tag`) MAC Offset & `mtd3` (`wifi`) Caldata Check (**Critical**)
- [x] Verified live `mtd2` (`tag`) via U-Boot `nand read`: factory MAC0 **`a8:02:db:a3:a3:84`** sits at exact offset **`0x1e`** (and MAC1 `a8:02:db:a3:a3:85` at `0x36`), matching H3600/E2631 (`macaddr@1e`). Model string `ZXHN E1600`, serial `HN5LN81M3A19450`, region `1600@CTCC`.
- [x] Verified live `mtd3` (`wifi`) is completely erased (`0xFF`). Stock `mt7915` reads calibration from on-chip **eFuse** (`efuse = 10000012`, `eeFlashId = 7915`).

### 3.4 PCIe, Wi-Fi & Ethernet Mapping
- [x] Confirmed **dual-PCIe MT7915D**: `pcie0` (`0000:00:00.0`, `14c3:7915`) + `pcie1` (`0000:01:00.0`, `14c3:7916`); `output gpio:55` (`&gpio3 7`) matches PCIe power/enable.
- [x] Confirmed **4× internal GEPHYs** at MDIO `0x0A`–`0x0D` (`sw_wan_port=3` = WAN, `ports 0..2` = LAN). Exact physical jack order (`lan1..lan3` vs `wan`) will be cable-verified in OpenWrt `initramfs`.

### 3.5 GPIO LEDs & Buttons
- [x] Verified from kernel `LedGpioInit`/`KeyGpioInit` + live U-Boot `gpiotest`:
  - LEDs (active-low): **GPIO 50 (`&gpio3 2`)** = Red, **GPIO 8 (`&gpio0 8`)** = Green (both ON = Yellow).
  - Buttons (active-low): **GPIO 20 (`&gpio1 4`)** = Reset (top), **GPIO 18 (`&gpio1 2`)** = WPS/Mesh (bottom).

---

## 4. Mandatory Off-Device Backups (Before Any Flash Write)

> **Status**: Stock Linux `ZE1600 login:` root password is locked (tested common ZTE CTCC passwords), so full off-device backups will be captured in **Phase 2** immediately after booting the **read-only-flash OpenWrt `initramfs` `uImage-ramboot`** over Ethernet to the Windows PC (`192.168.1.100`).

- [ ] Back up **`mtd1` (`Bootloader`)**, **`mtd2` (`tag`)**, **`mtd3` (`wifi`)**, **`mtd4` (`usercfg`)**, **`mtd5` (`defcfg`)**, **`slot0` (`kernel1`)**, **`slot1` (`kernel2`)**, and full **`mtd0` (`Whole flash`, 128 MiB)** off-device using `nanddump` from read-only RAM-boot `initramfs` (see [firmware-and-entrypoint.md](./firmware-and-entrypoint.md#3-dumping-flash-images-u-boot-limitation--3-working-methods)).
- [ ] Verify SHA-256 checksums and exact byte sizes of all dumped `.bin` files on your host PC.

---

## 5. Build Environment & Baseline Verification (Host PC)

- [ ] **Linux build host** (Ubuntu/Debian/Arch, >= 30 GB free disk, standard OpenWrt build prerequisites installed).
- [ ] **Target base selected**: Clone OpenWrt + `openwrt/openwrt` PR #25469 (`ghahramani:pr-zte-zxhn-h3600` / `Zlion-Y/openwrt-sanechips-mirror`) and reference `Zlion-Y/zte-e2631-openwrt` for 4-port USB-less board DTS, SPI-NAND IDs, and `tools/mkfactory.mjs`.
- [ ] **Soft-float ABI verified**: Confirm `CONFIG_TARGET_sanechips=y` builds soft-float ARMv7 (`CPU_TYPE:=cortex-a9`, no `vfp`/`neon`).
- [ ] **First build target = `initramfs` `uImage-ramboot` ONLY**: Confirm image header has load/entry `0x48008000` (`mkimage -l`), USB nodes disabled, and test via U-Boot `tftp 0x42000000` + `bootm 0x42000000` before ever building a persistent flash image.
