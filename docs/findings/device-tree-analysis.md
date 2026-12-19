# Device Tree (DTS/DTB) Analysis & Porting Guide

This document analyzes the vendor Device Tree extracted from the local firmware images and maps every node to the modern **Linux 6.18 `sanechips`** target (`openwrt/openwrt` PR #25469 + `Zlion-Y/zte-e2631-openwrt`), concluding with a draft starter DTS blueprint for the **ZTE ZXHN E1600**.

---

## 1. Extracted Vendor DTBs

Both firmware images in `materials/1. E1600 convert to H3601/` embed an identical **6,534-byte (`0x1986`)** DTB appended to `zImage` (`CONFIG_ARM_APPENDED_DTB=y`) — **Verified (Local Firmware)**:

| Source File | Valid FDT Offset | Size | SHA-256 | Decompiled Output |
|---|---:|---:|---|---|
| `upgrade.bin` (`V9.1.0P2_VN2`) | `0x00352264` | 6,534 B (`0x1986`) | `d5611520fc550d48bc578ab2b8d03aa5a4f5bc6e95d8c54db7da8c554a1f975a` | [upgrade-vn2.dts](./dts/upgrade-vn2.dts) (329 lines) |
| `upgrade-brazil.bin` (`V9.1.0P3_ZT360`) | `0x0035047c` | 6,534 B (`0x1986`) | `d5611520fc550d48bc578ab2b8d03aa5a4f5bc6e95d8c54db7da8c554a1f975a` | [upgrade-brazil.dts](./dts/upgrade-brazil.dts) (329 lines) |

- `diff -u upgrade-vn2.dts upgrade-brazil.dts` is empty (**Verified (Local Firmware)**).
- **False-Positive FDT Magic Hits**: Scanning for `0xd00dfeed` also hits `mtd1.bin` (`0x00040298`, `0x000407a0`) and `zImage` (`0x00000c14` in both upgrade images). These have invalid `totalsize`/version fields and are ARM machine code / compressed data, not DTBs (**Verified (Local Firmware)**).

---

## 2. Node-by-Node Comparison: Vendor Linux 4.1.25 vs Mainline Linux 6.18

| Vendor DTB Node ([upgrade-vn2.dts](./dts/upgrade-vn2.dts)) | Mainline `6.18` (`zx279128s.dtsi` / Board DTS) | Key Delta & Porting Notes | Readiness |
|---|---|---|---|
| Root (`zte,zx279128-smp`), `cpus`, `gic`, `timer@00800200`, `watchdog@00800620`, `iram@200000` | `zte,zx279128s`, `scu@800000`, `sram@200800` (`mmio-sram`), `gic`, `timer`, `twd` | Compatible updated to `zte,zx279128s-smp`; `iram` replaced by `mmio-sram` + `platsmp-zx279128s.c`. | **Ready** (PR #25469) |
| `l2-cache-controller@0x00c00000` (`arm,pl310-cache`) | `l2cc: cache-controller@c00000` | Mainline adds `arm,shared-override;` and `zte,l2c-io-read-lock;` to prevent PCIe/PL310 bus deadlocks. | **Ready** (PR #25469) |
| `memory` (128M) + `memory@40000000` (512M) | `memory@40000000` (`reg = <0x40000000 0x10000000>`) | Vendor DTB has duplicate nodes overridden by cmdline; OpenWrt sets 256M in board DTS (`CONFIG_ARM_ATAG_DTB_COMPAT=y`). | **Needs Board Tuning** |
| `topcrm@94000000`, `lsp0crpm@94400000`, `lsp1crpm@9a100000` | `topcrm`, `crm2@94100000`, `lsp0crpm`, `lsp1crpm`, `pinmux@94200000` | Replaced vendor `ZX279127-*` nodes with mainline CCF + reset bindings + `pinctrl-single`. | **Ready** (PR #25469) |
| `serial@0x94404000`, `serial@0x94405000` (`zte,ZX279127-uart`) | `serial0@94404000`, `serial1@94405000` (`arm,pl011`, `periphid = <0x0018c011>`) | Patch `001` restores ZX29 PL011 support; `dtsi` leaves `disabled`, board DTS must set `status = "okay"`. | **Ready** (PR #25469) |
| `spifc@94406000` (`zte,ZX279127-spifc`) | `spifc: spi@94406000` (`zte,zx279128s-spifc`) + `flash@0` (`spi-nand`) | Rewritten for `spi-mem` + `spi-nand`; board DTS defines `fixed-partitions` & `nvmem-layout` on `tag`. | **Needs Board Tuning** |
| `nand@00d80000` (`denali,denali-nand-dt`) | Omitted | Unused on SPI-NAND boards (`# CONFIG_MTD_NAND_ZTE_DENALI is not set`). | **N/A (Unused)** |
| `mdio@9a101000`, `gephy@9b000000`, `pon@92000000`, `npp@921c0000`, `tm@92340000`, `pp@92380000`, `idm@921c8000` | `mdio@9a101000`, `gmac: ethernet@92000000` (`switchdev` + `phylink` + PPE) | Unified into `gmac` + `ethernet-ports`; `zte-e2631-openwrt` adds IDM/FFE offload (`034`/`035`). | **Needs On-Device Verification** |
| `pcie@10000000` (`zte,ZX279127-pcie`, missing `reg`) | `pcie0@f000000`, `pcie1@f100000` + `pcie0_phy`/`pcie1_phy` | Mainline fixes `reg`/`ranges`/`dma-ranges`; board DTS adds `reset-gpios`/`enable-gpios` + `mt76` caldata. | **Needs On-Device Verification** |
| `usb@09000000` (`dwc2`), `usb@09100000` (`dwc3`) | `usb: usb@9100000` (`zte,zx279128s-dwc3`) | E1600 has no external USB port; keep `status = "disabled"`. | **Ready (Disabled)** |
| *(Absent from vendor DTB)* | `gpio0..gpio5@94407000..94407140`, `gpio-leds`, `gpio-keys-polled` | `gpio-zx279128s.c` ready in PR #25469; LED/button GPIOs are board-specific. | **Needs On-Device Verification** |
| `i2c@9a102000/3000`, `ssp@9a105000`, `tdm@9a106000`, `dwmmc0@08980000`, `temp@94100034`, `mg-crm@00804000` | Omitted in PR #25469 (`temp` in `ZTE-z50x-OpenWRT`) | FXS/TDM/SD not present on E1600. | **N/A** |

---

## 3. Deep-Dive on Critical DTS Deltas

### Memory & `bootargs`
- `config-6.18` in PR #25469 forces `CONFIG_CMDLINE="console=ttyAMA0,115200n8"` (`CONFIG_CMDLINE_FORCE=y`) because stock U-Boot passes `root=/dev/mtdblock8 ro rootfstype=jffs2 mem=$(memsize)` via ATAGs (**Verified (Upstream/Community Code)** & **Verified (Local Firmware)**).

### UART (`serial0`)
- `zx279128s.dtsi` models `serial0@94404000` as `"arm,pl011", "arm,primecell"` with `arm,primecell-periphid = <0x0018c011>` (`001-amba-serial-amba-pl011-Bring-back-zx29-UART-support.patch`) and `status = "disabled"` (**Verified (Upstream/Community Code)**). The E1600 board DTS **must** enable `serial0` (`status = "okay"`). (Note: the standalone `Zlion-Y/e2631-mainline-zx279128s` kernel repository instead used a custom `0x001feffe` ID with `earlycon=zteuart,0x94404000`, which accounts for the different `periphid` value if comparing both repos.)

### Clocks, Resets & PL310 L2C
- `topcrm@94000000` is registered via `CLK_OF_DECLARE`, which marks it `OF_POPULATED`. As documented in `zx279128s-zte-zxhn-e2631.dts`, child `reboot` / `pcie0_phy` / `pcie1_phy` nodes under `topcrm` may fail to probe unless handled outside `topcrm` or in platform code (**Verified (Upstream/Community Code)**).
- `l2cc` must retain `zte,l2c-io-read-lock;` from `zx279128s.dtsi` to prevent Wi-Fi/PCIe bus deadlocks (**Verified (Upstream/Community Code)**).

### SPI-NAND `spifc` & MTD Partition Layout Differences
- **Critical Slot Offset Difference**:
  - Local `vmlinux-vn2.bin` (`0x4a7738`): `kernel1` @ `0x700000` (25 MiB), `kernel2` @ **`0x2000000`** (25 MiB) (**Verified (Local Firmware)**).
  - PR #25469 H3600: `kernel` (`0x700000`, 4 MiB) + `slot0_gap` (27 MiB) + `trailer` (`0x2600000`, 1 MiB) + `stock` @ **`0x2700000`** (32 MiB) + `ubi` @ `0x4700000` (57 MiB) (**Verified (Upstream/Community Code)**).
  - `zte-e2631-openwrt` E2631: `slot0` @ `0x700000` (28 MiB), `slot1` @ **`0x2300000`** (28 MiB), `userdata` @ `0x3f00000` (47 MiB) (**Verified (Upstream/Community Code)**).
- **Verified on Live E1600** ([logs/serial-boot-log.txt](../../logs/serial-boot-log.txt)): Live E1600 matches **E2631's 28 MiB dual-slot layout** — `slot0` @ `0x00700000` (28 MiB, hdr `0x01fc0000`), `slot1` @ **`0x02300000`** (28 MiB, hdr `0x03bc0000`), SPI-NAND is `Foresee FS35ND01G-S1Y2QWFI100` (**JEDEC `0xcd 0xea`**).

### Ethernet Switch, GEPHY & MAC Addressing
- H3600/H1600 has 5 ports: 4 internal GEPHYs (`phy10..13` @ MDIO `0xa..0xd`, `phy-mode = "internal"`) + 1 external `ZX5201` WAN PHY (`phy8` @ MDIO `8`, `phy-mode = "gmii"`, `ext_phy_pins`).
- E2631 has 4 ports: 4 internal GEPHYs (`phy10..13` @ MDIO `0xa..0xd`) for `lan1..lan3` + `wan` (`gmac_port4` disabled, no `ZX5201`).
- **Verified on Live E1600** ([logs/uboot-probing.txt](../../logs/uboot-probing.txt), [logs/uboot-tftp-test.txt](../../logs/uboot-tftp-test.txt)): E1600 uses **4× internal GEPHYs at MDIO `0x0A`–`0x0D`** (`OUI 0x212E54`, Model `0x03`, Rev `0x01`, no external PHY), `PHY 0x0C` = `mac 2`, `sw_wan_port = 3` (`PHY 0x0D`, grey WAN port). Exact physical `lan1..lan3` jack order will be cable-verified in `initramfs`.
- **Verified on Live E1600 `mtd2` (`tag`)**: Factory MAC0 (`a8:02:db:a3:a3:84`) sits at exact offset **`0x1e`** (`macaddr@1e`, with MAC1 `a8:02:db:a3:a3:85` at `0x36`), matching H3600 and E2631 (whereas `materials/mtd2.bin` was from a different H3601 layout with MAC0 at `0x00d0`).

### PCIe, Wi-Fi & Calibration
- H3600 (MT7915) and E2631 (MT7916) both use `reset-gpios = <&gpio3 5 GPIO_ACTIVE_LOW>` and `enable-gpios = <&gpio3 7 GPIO_ACTIVE_HIGH>` (**Verified (Upstream/Community Code)**). Live E1600 boot logs confirm `output gpio:55` (`&gpio3 7`) and **dual-PCIe `MT7915DAN`** (`14c3:7915` on `pcie0` + `14c3:7916` on `pcie1` HIF2 slave), so **both `&pcie0` and `&pcie1` must be enabled**.
- **Verified on Live E1600 `mtd3` (`wifi`)**: Live `mtd3` is completely erased (`0xFF`), and stock `mt7915` boots with on-chip **eFuse** (`efuse = 10000012`, `eeFlashId = 7915`).

### GPIO LEDs & Buttons
- PR #25469 uses `gpio-leds` (active-low) and `gpio-keys-polled` (`poll-interval = 50`; IRQ mode locked up H3600) (**Verified (Upstream/Community Code)**).
- **Verified on Live E1600** ([logs/serial-boot-log.txt](../../logs/serial-boot-log.txt), [logs/uboot-probing.txt](../../logs/uboot-probing.txt)): Active-low dual-color LED (`0` = ON, `1` = OFF): **GPIO 50 (`&gpio3 2`) = Red**, **GPIO 8 (`&gpio0 8`) = Green** (both ON = Yellow); active-low polled buttons: **GPIO 20 (`&gpio1 4`) = Reset** (top), **GPIO 18 (`&gpio1 2`) = WPS/Mesh** (bottom).

### USB
- Keep `usb` `status = "disabled"` (or omit `kmod-usb3`) to prevent bus-hang risks on USB-less boards (**Verified (Upstream/Community Code)**).

---

## 4. Hardware-Verified Starter DTS Blueprint (`zx279128s-zte-zxhn-e1600.dts`)

> [!NOTE]
> Updated from live hardware recon ([logs/serial-boot-log.txt](../../logs/serial-boot-log.txt) & [logs/uboot-probing.txt](../../logs/uboot-probing.txt)). Ready for **non-destructive TFTP `uImage-ramboot`** validation; confirm physical `lan1..lan3`/`wan` jack order and LED color assignment during `initramfs` testing before persistent flashing.

```dts
// SPDX-License-Identifier: GPL-2.0-or-later
/dts-v1/;

#include "zx279128s.dtsi"
#include <dt-bindings/gpio/gpio.h>
#include <dt-bindings/input/input.h>
#include <dt-bindings/leds/common.h>

/ {
	model = "ZTE ZXHN E1600";
	compatible = "zte,zxhn-e1600", "zte,zx279128s";

	aliases {
		serial0 = &serial0;
		led-boot = &led_status_green;
		led-failsafe = &led_status_red;
		led-running = &led_status_green;
		led-upgrade = &led_status_red;
	};

	chosen {
		stdout-path = "serial0:115200n8";
	};

	memory@40000000 {
		device_type = "memory";
		/* Verified: Zentel A3T2GF40CBF 256 MiB DDR3/DDR3L */
		reg = <0x40000000 0x10000000>;
	};

	leds {
		compatible = "gpio-leds";

		/* Verified active-low (0=ON, 1=OFF); both ON = yellow */
		led_status_green: green {
			color = <LED_COLOR_ID_GREEN>;
			function = LED_FUNCTION_STATUS;
			gpios = <&gpio0 8 GPIO_ACTIVE_LOW>;
		};

		led_status_red: red {
			color = <LED_COLOR_ID_RED>;
			function = LED_FUNCTION_STATUS;
			gpios = <&gpio3 2 GPIO_ACTIVE_LOW>;
		};
	};

	keys {
		compatible = "gpio-keys-polled";
		poll-interval = <50>;

		reset {
			label = "reset";
			linux,code = <KEY_RESTART>;
			gpios = <&gpio1 4 GPIO_ACTIVE_LOW>;
		};

		wps {
			label = "wps";
			linux,code = <KEY_WPS_BUTTON>;
			gpios = <&gpio1 2 GPIO_ACTIVE_LOW>;
		};
	};
};

&serial0 {
	status = "okay";
};

&usb {
	/* Confirmed unpopulated USB footprint (X3) on E1600 */
	status = "disabled";
};

&spifc {
	status = "okay";

	flash@0 {
		/* Verified: Foresee FS35ND01G-S1Y2QWFI100 (JEDEC 0xcd 0xea, 128 MiB) */
		compatible = "spi-nand";
		reg = <0>;
		spi-max-frequency = <104000000>;

		partitions {
			compatible = "fixed-partitions";
			#address-cells = <1>;
			#size-cells = <1>;

			/* Verified on live E1600 (matches ZTE E2631 28 MiB dual-slot geometry) */
			partition@0 {
				label = "Bootloader";
				reg = <0x00000000 0x00100000>;
				read-only;
			};

			partition@100000 {
				label = "tag";
				reg = <0x00100000 0x00100000>;
				read-only;

				nvmem-layout {
					compatible = "fixed-layout";
					#address-cells = <1>;
					#size-cells = <1>;

					/* Verified on live /dev/mtd2: a8:02:db:a3:a3:84 @ 0x1e */
					macaddr_tag_1e: macaddr@1e {
						reg = <0x1e 0x6>;
						#nvmem-cell-cells = <1>;
					};
				};
			};

			partition@200000 {
				label = "wifi";
				reg = <0x00200000 0x00100000>;
				read-only;
			};

			partition@300000 {
				label = "usercfg";
				reg = <0x00300000 0x00200000>;
				read-only;
			};

			partition@500000 {
				label = "defcfg";
				reg = <0x00500000 0x00200000>;
				read-only;
			};

			partition@700000 {
				label = "slot0";
				reg = <0x00700000 0x01c00000>;
				read-only;
			};

			partition@2300000 {
				label = "slot1";
				reg = <0x02300000 0x01c00000>;
				read-only;
			};

			partition@3f00000 {
				label = "userdata";
				reg = <0x03f00000 0x04000000>;
				read-only;
			};
		};
	};
};

&mdio {
	status = "okay";
	/* Verified: 4x internal GEPHYs at MDIO 0x0a..0x0d (OUI 0x212E54) */
};

&gmac {
	status = "okay";
	/* Verified: 4 internal ports, sw_wan_port=3 (confirm lan1..3 jack order in initramfs) */
};

&pcie0 {
	status = "okay";
	/* Verified: MT7915DAN primary PCIe (14c3:7915, eFuse caldata) */
	reset-gpios = <&gpio3 5 GPIO_ACTIVE_LOW>;
	enable-gpios = <&gpio3 7 GPIO_ACTIVE_HIGH>;
};

&pcie1 {
	status = "okay";
	/* Verified: MT7915DAN secondary HIF2 PCIe (14c3:7916) */
};
```
