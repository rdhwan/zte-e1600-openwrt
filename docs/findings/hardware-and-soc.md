# Hardware, SoC & Platform Architecture (`ZX279128S`)

This document details the silicon architecture, memory map, peripheral blocks, hardware comparisons across related ZTE routers, and UART access procedures for the **ZTE ZXHN E1600** (and its conversion target **ZXHN H3601**).

---

## 1. ZTE / Sanechips `ZX279128S` SoC Architecture

### Core CPU, SMP & Cache
- **SoC Identifier**: `ZX279128S` (**Verified (Local Firmware)** in `vmlinux-vn2.bin` `CONFIG_ARCH_ZX279128S=y` and `mtd1.bin` `Board: ZTE zx279128sevb`).
  - *Naming Note*: Some boards (such as the E2631) carry `ZX279128R` silkscreen while reporting `ZX279128S` in firmware/silicon (**Verified (Upstream/Community Code)** in `zte-e2631-openwrt`; `ZX279128R` also appears in `vmlinux-vn2.bin` symbols alongside `ZX279128S`).
- **CPU**: Dual-core ARMv7 Cortex-A9 (`cpu@0`, `cpu@1`, `414fc091`) @ 1 GHz (**Verified (Local Firmware)** & **Verified (Upstream/Community Code)**).
- **FPU / SIMD / ABI (Critical)**:
  - **NO VFP, NO NEON, NO hardware division**: `vmlinux-vn2.bin` `IKCONFIG` sets `# CONFIG_VFP is not set` (**Verified (Local Firmware)**). `Zlion-Y/e2631-mainline-zx279128s` confirmed on live `ZX279128S` silicon: `Features: half thumb fastmult edsp thumbee tls` (**Verified (Upstream/Community Code)**).
  - OpenWrt userspace **must** be compiled as soft-float (`CPU_TYPE:=cortex-a9` without `vfpv3`/`neon`).
- **SMP Bring-Up**:
  - Vendor DTB uses `enable-method = "zte,zx279128-smp"` with `iram@200000` (`reg = <0x200800 0x1000>`) (**Verified (Local Firmware)**).
  - Mainline Linux 6.18 (`zx279128s.dtsi`) uses `enable-method = "zte,zx279128s-smp"` with `sram@200800` (`mmio-sram` + `zte,zx279128s-smp-sram`) and `scu@800000` (**Verified (Upstream/Community Code)**).
- **L2 Cache (`arm,pl310-cache`)**:
  - Mapped at `0x00c00000` (size `0x1000`), unified L2 cache (**Verified (Local Firmware)**).
  - **Deadlock Errata Mitigation**: Mainline adds `arm,shared-override;` and `zte,l2c-io-read-lock;` plus kernel/driver patches (`005-ARM-l2c-Serialize-device-reads-with-cache-maintenanc.patch` and `mt76` `001-wifi-mt76-serialize-register-reads-with-outer-cache.patch`) to prevent SMP bus deadlocks between PCIe MMIO reads and PL310 cache maintenance (**Verified (Upstream/Community Code)**).
- **Interrupts, Timers & Watchdog**:
  - GIC (`arm,cortex-a9-gic`): `0x00801000` (dist, `0x1000`) / `0x00800100` (cpu, `0x100`) (**Verified (Local Firmware)**).
  - Global Timer (`arm,cortex-a9-global-timer`): `0x00800200` (`0x20`) (**Verified (Local Firmware)**).
  - TWD Watchdog (`arm,cortex-a9-twd-wdt`): `0x00800620` (`0x20`) (**Verified (Local Firmware)**).

### Memory Map & RAM
- **Physical RAM Base**: `0x40000000` (**Verified (Local Firmware)**).
- **Capacity**:
  - `mtd1.bin` U-Boot environment sets `memsize=256M` (256 MiB) (**Verified (Local Firmware)**).
  - Vendor DTB (`upgrade-vn2.dts`) contains two conflicting placeholder nodes: `/memory` (`0x40000000`, `0x08000000` = 128 MiB) and `/memory@40000000` (`0x40000000`, `0x20000000` = 512 MiB), overridden by kernel cmdline `mem=256M` (**Verified (Local Firmware)**).
  - Retail E1600 is 256 MiB, which **Needs On-Device Verification** on the live unit.

---

## 2. SoC Peripheral Blocks

The following blocks are present in [upgrade-vn2.dts](./dts/upgrade-vn2.dts) and `vmlinux-vn2.bin` (**Verified (Local Firmware)**), with mainline equivalents in PR #25469 / `zte-e2631-openwrt` (**Verified (Upstream/Community Code)**):

| Peripheral | Vendor DTB Node & Base | Mainline `6.18` Status | Notes |
|---|---|---|---|
| **SPI-NAND (`spifc`)** | `spifc@94406000` (`zte,ZX279127-spifc`) | `spifc: spi@94406000` (`spi-zx.c` + `spi-nand`) | Active flash controller (`CONFIG_MTD_NAND_ZTE_SPIFC=y`). |
| **Parallel NAND (Unused)** | `nand@00d80000` (`denali,denali-nand-dt`) | Omitted | Disabled in vendor `IKCONFIG` (`# CONFIG_MTD_NAND_ZTE_DENALI is not set`). |
| **UART0 / UART1** | `serial@0x94404000`, `serial@0x94405000` (`zte,ZX279127-uart`) | `serial0@94404000`, `serial1@94405000` (`arm,pl011`) | ZTE-modified PL011; `periphid = <0x0018c011>` + patch `001`. |
| **Ethernet / Switch / PHY** | `pon@92000000`, `npp@921c0000`, `tm@92340000`, `pp@92380000`, `idm@921c8000`, `gephy@9b000000`, `mdio@9a101000` | Unified `gmac: ethernet@92000000` (`switchdev` + `phylink`) + `mdio@9a101000` | `gephy` has 4x 1 MiB windows (`0x9b000000..0x9b300000`). E2631 adds PPE/FFE/IDM offload. |
| **PCIe** | `pcie@10000000` (`zte,ZX279127-pcie`, missing `reg`) | `pcie0@f000000`, `pcie1@f100000` + `pcie0_phy`/`pcie1_phy` | Hosts MediaTek Wi-Fi (`mt7915` / `mt7916`). |
| **USB** | `usb@09000000` (`dwc2`), `usb@09100000` (`dwc3`) | `usb@9100000` (`zte,zx279128s-dwc3`) | Present in silicon/vendor DTB; **keep disabled on E1600** (no external USB port). |
| **Clocks / Resets / Pinmux** | `topcrm@94000000`, `lsp0crpm@94400000`, `lsp1crpm@9a100000` | `topcrm`, `crm2@94100000`, `lsp0crpm`, `lsp1crpm`, `pinmux@94200000` | Full CCF + reset + `pinctrl-single` in PR #25469. |
| **GPIO** | *(Omitted from vendor DTB; handled by `LEDKEYDRV`)* | `gpio0..gpio5@94407000..94407140` (96 GPIOs) | 6 banks x 16 lines. |
| **I2C / SSP / TDM / SD / Temp** | `i2c@9a102000/3000`, `ssp@9a105000`, `tdm@9a106000`, `dwmmc0@08980000`, `temp@94100034` | Omitted in PR #25469 (`temp` in `ZTE-z50x-OpenWRT`) | `ssp`/`tdm` are for FXS/VoIP boards; `dwmmc0` is disabled. |

---

## 3. Hardware Comparison Across Related ZTE `ZX279128S` Boards

| Feature | **ZTE E1600** (Target — **Verified Live**) | **ZTE H3601** (`materials/`) | **ZTE H3600 / H1600** (PR #25469) | **ZTE E2631** (`zte-e2631-openwrt`) | **ZTE Z500** (`ZTE-z50x-OpenWRT`) |
|---|---|---|---|---|---|
| **SoC** | `ZXIC ZX279128R` silkscreen (`ZX279128S@A9,1000MHZ`, no VFP) | `ZX279128S` | `ZX279128S` | `ZX279128S` (`R` silkscreen, reports `S`) | `ZX279128S` |
| **RAM** | **256 MiB** (`ZENTEL A3T2GF40CBF` DDR3/DDR3L) | 256 MiB (`memsize=256M`) | 256 MiB or 512 MiB | 256 MiB DDR3 | *(community port)* |
| **Flash** | **128 MiB** (`FORESEE FS35ND01G-S1Y2QWFI100`, `0xcd 0xea`, WSON-8) | 128 MiB SPI-NAND | 128 MiB (`HYF1GQ4UDACAE` / `F50L1G41LB`) or 512 MiB (`HYF4GQ4UAACBE`) | 128 MiB SPI-NAND (`HYF1GQ4UTACAE` / `F35SQA001G`) | SPI-NAND |
| **Wi-Fi** | **AX1800 `MT7915DAN` + `MT7975DN`** (dual-PCIe `14c3:7915` + `14c3:7916`, eFuse) | AX1800 (`CDZTech.Com_2.4G/5G`) | AX3000 / MT7915 (`14c3:7915`) | AX3000 MT7916AN + MT7976DN (`14c3:7906/790a`) | MT7603E + MT7613BE |
| **Ethernet** | **4× GbE** (4× internal GEPHYs `0x0A`–`0x0D`, `sw_wan_port=3`, no ext PHY) | 4× GbE (1 WAN + 3 LAN) | 5× GbE (4 internal + 1 ext `ZX5201` WAN) | 4× GbE (4 internal: 1 WAN + 3 LAN) | 3× GbE |
| **USB** | **None** (`X3` unpopulated) | None | 1× USB 3.0 (`dwc3`) | None | None |
| **OpenWrt Status** | **Phase 1 Done — Ready for Phase 2 `initramfs`** | Shares target (`ZX279128S`) | **Supported** in PR #25469 (Linux 6.18) | **Supported** in `zte-e2631-openwrt` (Linux 6.18) | **Supported** in `ZTE-z50x-OpenWRT` (25.12.6 / 6.18.55) |

---

## 4. UART Serial Interface & On-Device Verification Checklist

### UART Connection Parameters (**Verified Live on PCB `71999E1600V9_200500`**)
- **Header Location**: **`X1`** (front side top-right below DC barrel jack / `MR2`; Pin 1 is the bottom square pad; middle 2 pins are TX/RX; outer 2 pins are VCC/GND). Ignore `X3` (unpopulated USB 2.0 footprint near white LAN port).
- **Baud / Framing**: `115200 8N1` (`baudrate=115200`, `console=ttyAMA0,115200n8`, `bootdelay=3`).
- **Wiring Safety**: Connect **TX, RX, and GND only** using a 3.3V USB-UART adapter. **Do NOT connect VCC**.
- **Bootloader Prompt**: Press/hold **`1`** at power-on and enter stock E1600 bootmode password **`5cE080@fyBD`** (verified in [logs/serial-uboot.txt](../../logs/serial-uboot.txt)).

### Live Hardware Verification Status (Phase 1 Completed)
All items below have been verified directly on the live E1600 ([logs/serial-boot-log.txt](../../logs/serial-boot-log.txt), [logs/uboot-probing.txt](../../logs/uboot-probing.txt), [logs/uboot-tftp-test.txt](../../logs/uboot-tftp-test.txt)):
1. **RAM & CPU**: Confirmed `ZX279128S@A9,1000MHZ` (`414fc091`), `256 MiB` (`ZENTEL A3T2GF40CBF`).
2. **SPI-NAND Chip ID**: Confirmed **`0xcd 0xea`** (`FORESEE FS35ND01G-S1Y2QWFI100`, 128 MiB, 2 KiB page, 64 B OOB, 128 KiB erase, 8-bit ECC; 7 bad blocks at multiples of block 113).
3. **MTD & Boot Slots**: Confirmed 28 MiB dual-slot: `slot0` (`kernel1`) @ `0x00700000` (hdr `0x01fc0000`), `slot1` (`kernel2`) @ **`0x02300000`** (hdr `0x03bc0000`). Factory MAC0 `a8:02:db:a3:a3:84` verified at `mtd2` offset **`0x1e`**.
4. **Wi-Fi PCI ID & Calibration**: Confirmed dual-PCIe **`MT7915DAN`** + `MT7975DN` (`14c3:7915` on `pcie0`, `14c3:7916` on `pcie1`), `mtd3` completely erased (`0xFF`), on-chip eFuse active (`efuse=10000012`, `eeFlashId=7915`).
5. **Ethernet Port & MDIO Mapping**: Confirmed 4× internal GEPHYs @ `0x0A`–`0x0D` (`OUI 0x212E54`), `PHY 0x0C` = `mac 2`, `sw_wan_port = 3` (`PHY 0x0D`). Exact `lan1..lan3` jack order to be cable-checked in `initramfs`.
6. **GPIO LEDs & Buttons**: Confirmed active-low LEDs `GPIO 50` (`&gpio3 2`) Red + `GPIO 8` (`&gpio0 8`) Green (both ON = Yellow); active-low buttons `GPIO 20` (`&gpio1 4`) Reset (top) + `GPIO 18` (`&gpio1 2`) WPS/Mesh (bottom).
