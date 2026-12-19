# ZTE ZXHN E1600 — OpenWrt Port

OpenWrt bring-up repository for the **ZTE ZXHN E1600** (`71999E1600V9_200500`, Sanechips/ZTE `ZX279128S`), built on Linux 6.18 via the `target/linux/sanechips` work from OpenWrt PR #25469 and `zte-e2631-openwrt`.

## Repository Layout

| Path | Purpose | Tracked |
|---|---|---|
| `upstream/openwrt` | Shallow git submodule (`Zlion-Y/openwrt-sanechips-mirror`, branch `pr-zte-zxhn-h3600`) | Submodule |
| `upstream/zte-e2631-openwrt` | Shallow git submodule (`Zlion-Y/zte-e2631-openwrt`, branch `main`) | Submodule |
| `overlay/` | E1600-specific kernel patches, DTS, image Makefile, and `base-files` overlays | Yes |
| `configs/` | OpenWrt `.config` fragments for Phase 2 `initramfs` and later builds | Yes |
| `scripts/` | Helper scripts to apply overlays, build, and verify images | Yes |
| `docs/` | Phase 1 hardware findings, vendor DTS dumps, and feasibility study | Yes |
| `logs/` | Captured UART cold-boot, U-Boot probing, and TFTP test logs | Yes |
| `plans/` | Milestone plans for Phase 1 research and Phase 2 RAM-boot | Yes |
| `backups/` | Off-device `nanddump` flash backups (`mtd0`–`mtd7`) | Ignored |
| `materials/` | Vendor firmware dumps and conversion files | Ignored |

> Keep `upstream/openwrt` and `upstream/zte-e2631-openwrt` clean; apply board changes via `overlay/` and `scripts/`.

## Verified Hardware (Phase 1 + Phase 2 Live Bring-Up)

| Component | Verified Value |
|---|---|
| SoC | `ZX279128S@A9,1000MHZ` (`ZX279128R` silkscreen), dual-core ARMv7 Cortex-A9 (`414fc091`) |
| ABI / FPU | Soft-float ARMv7 (`# CONFIG_VFP is not set`; no VFP, no NEON, no hw div) |
| RAM | 256 MiB DDR3/DDR3L (`ZENTEL A3T2GF40CBF`, `0x40000000`, `mem=256M`) |
| SPI-NAND | 128 MiB `FORESEE FS35ND01G-S1Y2QWFI100` (`0xcd 0xea`, 2 KiB page, 64 B OOB, 128 KiB erase, 4-bit on-die ECC per 512 B) |
| OpenWrt MTD (`mtd0`–`mtd7`) | `mtd0` `Bootloader` (`0x00000000`), `mtd1` `tag` (`0x00100000`), `mtd2` `wifi` (`0x00200000`), `mtd3` `usercfg` (`0x00300000`), `mtd4` `defcfg` (`0x00500000`), `mtd5` `slot0` (`0x00700000`), `mtd6` `slot1` (`0x02300000`), `mtd7` `userdata` (`0x03f00000`) |
| Dual-Slot MTD | 28 MiB slots: `slot0` @ `0x00700000` (hdr `0x01fc0000`), `slot1` @ `0x02300000` (hdr `0x03bc0000`) |
| Wi-Fi | Dual-PCIe `MT7915DAN` + `MT7975DN` (`14c3:7915` on `pcie0`, `14c3:7916` on `pcie1`), calibrated from `mtd2` (`wifi`) JFFS2 `caldata` (`0xe00` B, `15 79` magic) |
| Ethernet | 4x GbE, 4x internal GEPHYs @ MDIO `0x0A`–`0x0D` (`OUI 0x212E54`), `sw_wan_port = 3`, MAC0 @ `mtd1+0x1e` (`tag`) |
| LEDs | Active-low dual-color `VD2`: `GPIO 50` (`&gpio3 2`) Red, `GPIO 8` (`&gpio0 8`) Green |
| Buttons | Active-low: `GPIO 20` (`&gpio1 4`) Reset, `GPIO 18` (`&gpio1 2`) WPS/Mesh |
| USB | Unpopulated (`X3` empty); keep `status = "disabled"` |
| Bootloader | Stock U-Boot `2013.04` (UART `X1` `115200 8N1`, interrupt `1`) |

## Phase 2 Status & Safety Rules

**Phase 2 read-only RAM-boot is verified** (automatic Wi-Fi bring-up confirmed on `f9c43595...` with `phy0` `aa:02:db:a3:a3:86` + `phy1` `aa:02:db:a3:a3:87`, `HE20`/`HE80`; all 8 MTD partitions backed up off-device with SHA-256 verification).

1. **Read-only flash in `initramfs`**: Mark all SPI-NAND MTD partitions `read-only;` during RAM-boot validation.
2. **Load address `0x48008000`**: Always use `Build/uImage-ramboot` (`0x48008000`) for TFTP `bootm`; `0x40008000` collides with U-Boot DMA buffers.
3. **Never touch stock `mtd0` (`Bootloader`)** or overwrite `mtd1`–`mtd4` (`tag`, `wifi`, `usercfg`, `defcfg`).
4. **Back up before any write**: Dump and SHA-256 verify `mtd0`–`mtd7` off-device into `backups/` over Ethernet from the RAM-booted `initramfs` before attempting any persistent flash operation.
5. **Soft-float only**: Compile OpenWrt with `CPU_TYPE:=cortex-a9` (no VFP/NEON).
6. **L2C deadlock mitigation**: Keep `zte,l2c-io-read-lock;` enabled alongside the PL310 and `mt76` outer-cache serialization patches.

See [docs/findings/README.md](docs/findings/README.md) for the full feasibility study and [plans/zte-e1600-phase2-ramboot/README.md](plans/zte-e1600-phase2-ramboot/README.md) for the Phase 2 milestone plan.
