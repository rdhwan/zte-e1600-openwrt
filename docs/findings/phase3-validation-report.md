# Phase 3 Validation Report — OpenWrt `v25.12.6`, ACP Coherent DMA & PPE/IDM Offload

**Date**: 2026-12-20  
**Hardware**: ZTE ZXHN E1600 (`71999E1600V9_200500`)  
**Release / Kernel**: `OpenWrt 25.12.6 r33311-981c978eff` (tag `v25.12.6`, commit `64900e756efa667774214f9c6b17c113222e01f7`), `Linux 6.18.55`, SMP soft-float ARMv7, Load/Entry `0x48008000` (100% read-only MTD; 0 bytes written to flash).  
**UART Log**: [logs/openwrt-m3.txt](../../logs/openwrt-m3.txt)

---

## 1. Base Migration (`v25.12.6` + Linux `6.18.55`)

- `upstream/openwrt-25.12` is pinned to the exact OpenWrt release tag `v25.12.6` (`64900e756efa667774214f9c6b17c113222e01f7`). `upstream/openwrt` is kept untouched as a clean rollback baseline.
- A reproducible bridge is implemented in [scripts/apply-overlay-25.12.sh](../../scripts/apply-overlay-25.12.sh) + `overlay-25.12/`:
  - Bridges `target/linux/generic/{kernel-6.18,config-6.18,backport-6.18,pending-6.18,hack-6.18}`, `target/linux/sanechips/`, `package/kernel/gpio-button-hotplug`, and `package/kernel/linux/modules/{crypto,lib,netfilter,netsupport,other}.mk` from `upstream/openwrt`.
  - Applies a 3-line `include/kernel.mk` `collect_module_symvers` fallback for Linux `6.18` relative `Module.symvers` paths.
  - Adds [999-backport-net-h-6.18-enum.patch](../../overlay-25.12/package/kernel/mac80211/patches/build/999-backport-net-h-6.18-enum.patch) for `mac80211` compatibility with Linux `6.18`.
  - Adds [99-e1600-apk-feeds](../../overlay-25.12/target/linux/sanechips/base-files/etc/uci-defaults/99-e1600-apk-feeds) UCI-defaults script for official `25.12.6` `apk` repositories.
  - Hooks `-include Makefile.e1600` into `target/linux/sanechips/image/Makefile`.

### Verified Phase 3 `initramfs` Artifacts

| Milestone | Image Filename | Size (Bytes) | SHA-256 | Notes |
|---|---|---:|---|---|
| **M2 Baseline** | [openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-initramfs-m2-baseline.uImage](../../out/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-initramfs-m2-baseline.uImage) | `7,670,306` | `8b7c0f3da0a03f494a9b5ec80384939dd70a862f3d98b5404ed98932f4ec749d` | Clean `v25.12.6` + Linux `6.18.55` baseline |
| **M3 Offload/ACP** | [openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-initramfs.uImage](../../out/openwrt-25.12.6-sanechips-generic-zte_zxhn-e1600-initramfs.uImage) | `7,674,951` | `17671ccbb10127e703ce47652332d971a4ee409d8d3aebeed331d39fa6356f39` | Kernel vermagic `4d530cc7fcbf4abc92cb3fa1667701e7`; ACP + PPE/IDM + `mt76` `001`–`004` |

---

## 2. Curated Router `kmod-*` Build

Configured via [configs/e1600-phase3-25.12-initramfs.diffconfig](../../configs/e1600-phase3-25.12-initramfs.diffconfig):

- **Core Userland (Baked-in)**: `luci` (`uhttpd`), `iwinfo`/`libiwinfo`, `nand-utils`, `dropbear`, `openssh-sftp-server`, and custom BusyBox (`nc`, `tftp` get/put/blocksize).
- **Baked-in Kernel Modules (`=y`, 11)**: `mt7915e`, `mt7915-firmware`, `nft-offload`, `ppp`, `pppoe`, `wireguard`, `tun`, `nft-tproxy`, `nft-socket`, `nf-conntrack-netlink`, and `tcp-bbr`. All 6 tested baked-in modules (`wireguard`, `tun`, `tcp_bbr`, `nft_tproxy`, `nft_socket`, `nf_conntrack_netlink`) verified `OK` via `modprobe`.
- **Modular Kernel Modules (`=m`, 53 requested)**: Curated router/networking set covering SQM/CAKE (`sched-cake`, `sched-core`, `ifb`, `sched-ctinfo`, `sched-connmark`, `sched-flower`, `sched-bpf`, `sched-prio`, `sched-act-vlan`), firewall/NAT/diagnostics (`nft-bridge`, `nft-netdev`, `nft-queue`, `br-netfilter`, `nf-nathelper`, `nf-nathelper-extra`, `nf-nat6`, `nf-log`, `nf-log6`, `nft-compat`, `nft-connlimit`, `nft-xfrm`, `nft-dup-inet`, `nft-arp`, `inet-diag`, `netlink-diag`), multi-WAN/virtual links (`macvlan`, `veth`, `dummy`, `vrf`, `bonding`, `tcp-hybla`), tunnels/VPN (`ipsec`/`ipsec4`/`ipsec6`, `xfrm-interface`, `ip-vti`/`ip6-vti`, `gre`/`gre6`, `ipip`, `sit`, `ip6-tunnel`, `vxlan`, `fou`/`fou6`, `l2tp`/`l2tp-eth`/`l2tp-ip`, `pppol2tp`, `pptp`), plus `zram` and `ikconfig` (USB/SATA excluded).
  - Build output: **`143` `kmod-*.apk` packages** (`3.6 MiB` total + `packages.adb`, single consistent vermagic `4d530cc7fcbf4abc92cb3fa1667701e7`).

---

## 3. ACP Coherent DMA, PPE/IDM Offload & `mt76` Patches (`001`–`004`)

- **SoC-Generic E2631 Kernel Files & Patches**:
  - Copied `arch/arm/mach-zte/zx279128s.c` (`zx279128s_acp_init` `postcore_initcall`), `drivers/net/ethernet/zte/zx279128s-{eth.h,main.c,ppe.c,idm.c,ffe.c}`, and `drivers/net/ethernet/zte/zx-ffe-ops.h`.
  - Copied audited patches `031` (PCIe speed-lift gate), `034` (FFE control plane), `035` (IDM offload), and `036` (FORESEE SPI-NAND fix).
  - Explicitly kept `# CONFIG_ZX_FFE is not set` in `target/linux/sanechips/config-6.18` — running proven **PPE + Wi-Fi IDM** hardware offload without FFE.
- **Rollback-Safe DTS Scoping**:
  - Enabled `acp@a20000` (`zte,zx279128s-acp`) and `dma-coherent;` on `&pcie0`, `&pcie1`, and `&gmac/idm` (explicitly **NOT** `&gmac`) strictly inside [overlay-25.12/target/linux/sanechips/dts/zx279128s-zte-zxhn-e1600.dts](../../overlay-25.12/target/linux/sanechips/dts/zx279128s-zte-zxhn-e1600.dts), leaving `overlay/` untouched for clean rollback.
  - `scripts/verify-ramboot.sh` enforces the ACP safety invariant on both the appended FDT and `vmlinux`.
- **Rebased E2631 `mt76` Patches (`001`–`004`)**:
  - Rebased with `0-fuzz` on `mt76-2026.03.19~39c960c3` under `overlay-25.12/package/kernel/mt76/patches/`:
    - `001-wifi-mt76-serialize-register-reads-with-outer-cache.patch` (`U outer_io_lock` verified)
    - `002-mt7915-use-caldata-file-before-efuse.patch`
    - `003-mt7915-rate-limit-station-WTBL-polling-on-tx-free.patch` (`sta_poll_ms` verified)
    - `004-mt76-mmio-skip-outer-sync-on-coherent-register-writes.patch` (`mt76_mmio_wr_coherent` verified)

---

## 4. Live Hardware Validation & Benchmarks

Booted non-destructively in RAM on the physical ZTE ZXHN E1600 (`OpenWrt 25.12.6 r33311-981c978eff`, `Linux 6.18.55`, SMP soft-float ARMv7, 8 read-only MTD partitions on `FS35ND01G`). **0 bytes written to flash**, confirmed by a clean reboot back to stock firmware.

### Subsystem & Offload Verification

| Subsystem | Result | Live Evidence |
|---|---|---|
| **ACP Coherent DMA** | **PASS** | `[0.031947] zx279128s: ACP window on, PCIe and IDM DMA is cache-coherent` |
| **IDM Hardware Offload** | **PASS** | `[1.174623] zx279128s-eth 92000000.ethernet: IDM: up, interrupt, ring 0x4e040000` (GIC SPI 38 / IRQ 70 `zx-idm`: **`22,893` interrupts** on CPU 1 during Wi-Fi traffic, 0 errors); `[1165.664105] zx279128s-eth 92000000.ethernet: IDM: flows of Wi-Fi stations on br-lan offloaded` |
| **Baked-in `kmods` (`=y`)** | **PASS** | All 6 tested modules (`wireguard`, `tun`, `tcp_bbr`, `nft_tproxy`, `nft_socket`, `nf_conntrack_netlink`) loaded `OK` via `modprobe` |
| **Official `25.12.6` Feeds** | **PASS** | `apk update` succeeded with **`9,049` packages** and **0 404s** |
| **Local `=m` `kmod` Install** | **PASS** | `kmod-sched-core` + `kmod-sched-cake` installed cleanly via `apk add --allow-untrusted --force-non-repository`; `modprobe sch_cake` loaded (`36864`) |
| **Dual-Band Wi-Fi 6 APs** | **PASS** | `phy0` (2.4 GHz `HE20`, `aa:02:db:a3:a3:86`) and `phy1` (5 GHz `HE80`, `aa:02:db:a3:a3:87`, **`567.1 MBit/s` TX / `720.6 MBit/s` RX** PHY rate, 2×2 MIMO, `-57 dBm`) |

### Throughput Benchmarks

| Path / Workload | Measured Result | Notes |
|---|---|---|
| **Wi-Fi ↔ Wi-Fi** (`5 GHz`, phone ↔ laptop) | **235 Mbps avg** | ~470+ Mbps one-way radio throughput |
| **Bridged Wi-Fi ↔ LAN** (`5 GHz` ↔ `lan2` @ `1000/full`) | **230–318 Mbps** (`iperf3`) | Initial `75–90 Mbps` on `lan1` was caused by `lan1` negotiating `100/100`; switching to `lan2` at `1000/1000` immediately unlocked `230–318 Mbps` |
| **WAN ↔ Wi-Fi/LAN** (`speedtest.net`) | **100 Mbps** | Full ISP cap under PPE + IDM offload |

---

## 5. Key Discoveries & Phase 4 Tuning Recommendations

### RAM-Boot `128 MiB` + CMA OOM Quirk

`uImage-ramboot` loads at `0x48008000`, which exposes only **`128 MiB` RAM** out of the board's `256 MiB`. Combined with `CONFIG_CMA_SIZE_MBYTES=32` and the default `vm.min_free_kbytes=16384`, non-CMA free memory dropped below the 16 MiB watermark and triggered OOM during `apk` and sustained `318 Mbps` `iperf3` runs.

- **Immediate Mitigation**: Lowering `vm.min_free_kbytes=4096` resolved the `apk` OOM immediately.
- **Phase 4 Resolution**: Persistent flash boot at `0x40008000` unlocks the full **`256 MiB` RAM** and moves the rootfs out of RAM (~`+146 MiB` free RAM headroom).

### Phase 4 Polish Items

1. Include `e2631-netune` for dual-core IRQ/RPS/XPS spreading and `ethtool -A <port> rx off tx off` to eliminate GEPHY PAUSE frame caps and ensure clean `1G` link renegotiation.
2. Bake `vm.min_free_kbytes=4096` and `net.core.netdev_max_backlog=4096` into `/etc/sysctl.d/`.
3. Optionally configure a local or hosted `packages.adb` repository URL for the `143` custom `kmod-*.apk` packages.
4. Package persistent Phase 4 images targeting `slot1` (`0x02300000`) while keeping stock `Bootloader` (`mtd0`), `tag` (`mtd1`), `wifi` (`mtd2`), and stock `slot0` untouched.
