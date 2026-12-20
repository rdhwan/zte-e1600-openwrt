#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OPENWRT_SRC="${REPO_ROOT}/upstream/openwrt"
OPENWRT_DIR="${REPO_ROOT}/upstream/openwrt-25.12"
E2631_PATCH_DIR="${REPO_ROOT}/upstream/zte-e2631-openwrt/overlay/target/linux/sanechips/patches-6.18"
E2631_FILES_DIR="${REPO_ROOT}/upstream/zte-e2631-openwrt/overlay/target/linux/sanechips/files"
OVERLAY_DIR="${REPO_ROOT}/overlay"
OVERLAY_2512_DIR="${REPO_ROOT}/overlay-25.12"

TARGET_REL="target/linux/sanechips"
TARGET_DIR="${OPENWRT_DIR}/${TARGET_REL}"
TARGET_PATCH_DIR="${TARGET_DIR}/patches-6.18"

E2631_PATCHES=(
	"029-mtd-jffs2-program-once-clean-marker-in-data.patch"
	"030-jffs2-skip-rest-of-block-after-in-data-marker.patch"
	"031-pci-gate-link-retrain-speed-lift-by-vendor-device.patch"
	"033-mtd-parsers-add-ZX279128S-slot-partition-parser.patch"
	"034-zte-add-the-ZX279128S-FFE-control-plane.patch"
	"035-net-ethernet-zte-build-the-ZX279128S-IDM-offload.patch"
	"036-mtd-spinand-fix-support-for-FORESEE.patch"
	"039-mtd-spinand-preserve-e2631-bad-block-markers.patch"
)

E2631_FILES=(
	"arch/arm/mach-zte/zx279128s.c"
	"drivers/mtd/parsers/zx279128s-slotpart-core.c"
	"drivers/net/ethernet/zte/zx-ffe-ops.h"
	"drivers/net/ethernet/zte/zx279128s-eth.h"
	"drivers/net/ethernet/zte/zx279128s-ffe.c"
	"drivers/net/ethernet/zte/zx279128s-idm.c"
	"drivers/net/ethernet/zte/zx279128s-main.c"
	"drivers/net/ethernet/zte/zx279128s-ppe.c"
)

GENERIC_618_ITEMS=(
	"target/linux/generic/kernel-6.18"
	"target/linux/generic/config-6.18"
	"target/linux/generic/backport-6.18"
	"target/linux/generic/pending-6.18"
	"target/linux/generic/hack-6.18"
)

BRIDGED_MK_FILES=(
	"package/kernel/linux/modules/crypto.mk"
	"package/kernel/linux/modules/lib.mk"
	"package/kernel/linux/modules/netfilter.mk"
	"package/kernel/linux/modules/netsupport.mk"
	"package/kernel/linux/modules/other.mk"
)

PATCHED_FILES=(
	"include/kernel.mk"
)

BRIDGED_DIRS=(
	"package/kernel/gpio-button-hotplug"
)

# Optional overrides (e.g. if a v25.12.6 package fails on Linux 6.18.55)
EXTRA_PATHS=(
	"package/kernel/mt76/patches/001-wifi-mt76-serialize-register-reads-with-outer-cache.patch"
	"package/kernel/mt76/patches/002-mt7915-use-caldata-file-before-efuse.patch"
	"package/kernel/mt76/patches/003-mt7915-rate-limit-station-WTBL-polling-on-tx-free.patch"
	"package/kernel/mt76/patches/004-mt76-mmio-skip-outer-sync-on-coherent-register-writes.patch"
	"package/kernel/mac80211/patches/build/999-backport-net-h-6.18-enum.patch"
	"tools/e1600-mkfactory.mjs"
	"configs/e1600-verhdr-seed.bin"
	"package/firmware/e1600-fwslot"
)

reset_touched() {
	if [[ ! -d "${OPENWRT_DIR}" ]]; then
		echo "Error: ${OPENWRT_DIR} not found" >&2
		exit 1
	fi

	# Restore tracked modified files only for touched paths
	for rel in "${BRIDGED_MK_FILES[@]}" "${BRIDGED_DIRS[@]}" "${PATCHED_FILES[@]}"; do
		git -C "${OPENWRT_DIR}" checkout -- "${rel}" 2>/dev/null || true
	done

	# Remove bridged untracked paths (never touch dl/, build_dir/, staging_dir/, tmp/, .config, feeds/)
	rm -rf "${TARGET_DIR}"
	for rel in "${GENERIC_618_ITEMS[@]}" "${EXTRA_PATHS[@]}"; do
		rm -rf "${OPENWRT_DIR}/${rel}"
		git -C "${OPENWRT_DIR}" checkout -- "${rel}" 2>/dev/null || true
	done
}

usage() {
	cat <<'EOF'
Usage: scripts/apply-overlay-25.12.sh [--reset]

Default (no arguments):
  1. Resets only overlay-touched paths in upstream/openwrt-25.12/
     without touching dl/, build_dir/, staging_dir/, tmp/, .config, or feeds/.
  2. Bridges Linux 6.18 generic files, target/linux/sanechips/, and
     crypto/lib/netfilter/netsupport/other kernel module makefiles from upstream/openwrt/.
  3. Copies audited E2631 patches (029, 030, 031, 033, 034, 035, 036, 039)
     and SoC-generic ACP/PPE/IDM/FFE + slotpart-core kernel files from
     upstream/zte-e2631-openwrt.
  4. Configures ZX_FFE=n, MTD_ZX279128S_SLOTPART=y, and CMDLINE_FORCE in
     target config-6.18.
  5. Applies overlay/ and overlay-25.12/ onto upstream/openwrt-25.12/.
  6. Hooks -include Makefile.e1600 into target/linux/sanechips/image/Makefile.

Options:
  --reset    Remove bridged/overlay paths and restore touched tracked files.
  -h, --help Show this help message.
EOF
}

case "${1:-}" in
	--reset)
		reset_touched
		echo "Reset touched overlay paths in upstream/openwrt-25.12."
		exit 0
		;;
	-h|--help)
		usage
		exit 0
		;;
	"")
		;;
	*)
		echo "Error: unknown argument: $1" >&2
		usage >&2
		exit 1
		;;
esac

if [[ ! -d "${E2631_PATCH_DIR}" ]]; then
	echo "Error: E2631 patch directory not found: ${E2631_PATCH_DIR}" >&2
	exit 1
fi

reset_touched

# Bridge Linux 6.18 generic files
for rel in "${GENERIC_618_ITEMS[@]}"; do
	src="${OPENWRT_SRC}/${rel}"
	dst="${OPENWRT_DIR}/${rel}"
	if [[ ! -e "${src}" ]]; then
		echo "Error: required 6.18 source not found: ${src}" >&2
		exit 1
	fi
	cp -a "${src}" "${dst}"
	echo "Bridged ${rel}"
done

# Bridge target/linux/sanechips/
cp -a "${OPENWRT_SRC}/${TARGET_REL}" "${TARGET_DIR}"
echo "Bridged ${TARGET_REL}/"

# Bridge kernel module makefiles with 6.18 guards
for rel in "${BRIDGED_MK_FILES[@]}"; do
	src="${OPENWRT_SRC}/${rel}"
	dst="${OPENWRT_DIR}/${rel}"
	if [[ ! -f "${src}" ]]; then
		echo "Error: required mk file not found: ${src}" >&2
		exit 1
	fi
	cp -a "${src}" "${dst}"
	echo "Bridged ${rel}"
done

# Bridge packages that need Linux 6.18 API updates
for rel in "${BRIDGED_DIRS[@]}"; do
	src="${OPENWRT_SRC}/${rel}"
	dst="${OPENWRT_DIR}/${rel}"
	if [[ ! -d "${src}" ]]; then
		echo "Error: required dir not found: ${src}" >&2
		exit 1
	fi
	rm -rf "${dst}"
	cp -a "${src}" "${dst}"
	echo "Bridged ${rel}/"
done

# Copy audited E2631 patches
mkdir -p "${TARGET_PATCH_DIR}"
for patch in "${E2631_PATCHES[@]}"; do
	src="${E2631_PATCH_DIR}/${patch}"
	if [[ ! -f "${src}" ]]; then
		echo "Error: required patch not found: ${src}" >&2
		exit 1
	fi
	cp -a "${src}" "${TARGET_PATCH_DIR}/${patch}"
	echo "Copied E2631 patch: ${patch}"
done

# Copy verified SoC-generic E2631 ACP/PPE/IDM/FFE kernel files
for rel in "${E2631_FILES[@]}"; do
	src="${E2631_FILES_DIR}/${rel}"
	dst="${TARGET_DIR}/files/${rel}"
	if [[ ! -f "${src}" ]]; then
		echo "Error: required E2631 file not found: ${src}" >&2
		exit 1
	fi
	mkdir -p "$(dirname "${dst}")"
	cp -a "${src}" "${dst}"
	echo "Copied E2631 file: ${rel}"
done

# Ensure Phase 4 kernel config defaults are set idempotently without duplicates
CONFIG_618="${TARGET_DIR}/config-6.18"
if [[ -f "${CONFIG_618}" ]]; then
	sed -i \
		-e '/^CONFIG_ZX_FFE=/d' \
		-e '/^# CONFIG_ZX_FFE is not set$/d' \
		-e '/^CONFIG_MTD_ZX279128S_SLOTPART=/d' \
		-e '/^# CONFIG_MTD_ZX279128S_SLOTPART is not set$/d' \
		-e '/^CONFIG_CMDLINE_FORCE=/d' \
		-e '/^# CONFIG_CMDLINE_FORCE is not set$/d' \
		-e '/^CONFIG_CMDLINE=/d' \
		-e '/^# CONFIG_CMDLINE is not set$/d' \
		"${CONFIG_618}"
	cat >> "${CONFIG_618}" <<'EOF'

# CONFIG_ZX_FFE is not set
CONFIG_MTD_ZX279128S_SLOTPART=y
CONFIG_CMDLINE_FORCE=y
CONFIG_CMDLINE="console=ttyAMA0,115200n8 root=/dev/mtdblock7"
EOF
	echo "Updated ${TARGET_REL}/config-6.18 with Phase 4 defaults."
fi

# Apply base overlay/
if [[ -d "${OVERLAY_DIR}" ]]; then
	cp -a "${OVERLAY_DIR}/." "${OPENWRT_DIR}/"
	echo "Applied overlay/ onto upstream/openwrt-25.12/."
fi

# Apply v25.12.6-specific overlay-25.12/
if [[ -d "${OVERLAY_2512_DIR}" ]]; then
	cp -a "${OVERLAY_2512_DIR}/." "${OPENWRT_DIR}/"
	echo "Applied overlay-25.12/ onto upstream/openwrt-25.12/."
fi

# Copy E1600 verhdr seed template for factory image packing
if [[ -f "${REPO_ROOT}/configs/e1600-verhdr-seed.bin" ]]; then
	mkdir -p "${OPENWRT_DIR}/configs"
	cp -a "${REPO_ROOT}/configs/e1600-verhdr-seed.bin" "${OPENWRT_DIR}/configs/e1600-verhdr-seed.bin"
	echo "Copied configs/e1600-verhdr-seed.bin into upstream/openwrt-25.12/configs/."
fi

# Hook Makefile.e1600
IMAGE_MK="${TARGET_DIR}/image/Makefile"
if [[ -f "${TARGET_DIR}/image/Makefile.e1600" && -f "${IMAGE_MK}" ]]; then
	if ! grep -q 'Makefile\.e1600' "${IMAGE_MK}"; then
		sed -i 's|^$(eval $(call BuildImage))$|-include Makefile.e1600\n\n$(eval $(call BuildImage))|' "${IMAGE_MK}"
		echo "Hooked -include Makefile.e1600 into ${TARGET_REL}/image/Makefile."
	fi
fi

# Fix collect_module_symvers for Linux 6.18 relative Module.symvers paths
KERNEL_MK="${OPENWRT_DIR}/include/kernel.mk"
if [[ -f "${KERNEL_MK}" ]] && ! grep -q 'modules\.order' "${KERNEL_MK}"; then
	python3 - "${KERNEL_MK}" <<'PY'
import sys
path = sys.argv[1]
with open(path, "r") as f:
    text = f.read()
old = '\t\t\tgrep -F $$$$realdir $(PKG_BUILD_DIR)/$$$$subdir/Module.symvers >> $(PKG_BUILD_DIR)/Module.symvers.tmp; \\\n'
new = old + (
    '\t\t[ -s "$(PKG_BUILD_DIR)/Module.symvers.tmp" ] || [ "$(KERNEL_PATCHVER)" = "6.18" ] && \\\n'
    '\t\t\tsed \'s/\\.o$$$$//\' $(PKG_BUILD_DIR)/$$$$subdir/modules.order | \\\n'
    '\t\t\tgrep -Ff - $(PKG_BUILD_DIR)/$$$$subdir/Module.symvers >> $(PKG_BUILD_DIR)/Module.symvers.tmp; \\\n'
)
assert old in text, "expected pattern not found in include/kernel.mk"
with open(path, "w") as f:
    f.write(text.replace(old, new, 1))
PY
	echo "Patched include/kernel.mk collect_module_symvers for Linux 6.18."
fi
