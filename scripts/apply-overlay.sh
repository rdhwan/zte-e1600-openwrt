#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OPENWRT_DIR="${REPO_ROOT}/upstream/openwrt"
E2631_PATCH_DIR="${REPO_ROOT}/upstream/zte-e2631-openwrt/overlay/target/linux/sanechips/patches-6.18"
TARGET_REL="target/linux/sanechips"
TARGET_DIR="${OPENWRT_DIR}/${TARGET_REL}"
TARGET_PATCH_DIR="${TARGET_DIR}/patches-6.18"
OVERLAY_DIR="${REPO_ROOT}/overlay"

PHASE2_E2631_PATCHES=(
	"031-pci-gate-link-retrain-speed-lift-by-vendor-device.patch"
	"036-mtd-spinand-fix-support-for-FORESEE.patch"
)

reset_target() {
	if [[ ! -d "${TARGET_DIR}" ]]; then
		echo "Error: ${TARGET_DIR} not found" >&2
		exit 1
	fi
	git -C "${OPENWRT_DIR}" checkout -- "${TARGET_REL}"
	git -C "${OPENWRT_DIR}" clean -fd -- "${TARGET_REL}"
}

usage() {
	cat <<'EOF'
Usage: scripts/apply-overlay.sh [--reset]

Default (no arguments):
  1. Resets tracked/untracked files inside upstream/openwrt/target/linux/sanechips/
     without touching dl/, build_dir/, staging_dir/, tmp/, .config, or feeds/.
  2. Copies the audited Phase 2 patches (031, 036) from upstream/zte-e2631-openwrt.
  3. Copies overlay/ over upstream/openwrt/.

Options:
  --reset    Restore upstream/openwrt/target/linux/sanechips/ to stock submodule state.
  -h, --help Show this help message.
EOF
}

case "${1:-}" in
	--reset)
		reset_target
		echo "Reset ${TARGET_REL} to stock submodule state."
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

reset_target

mkdir -p "${TARGET_PATCH_DIR}"
for patch in "${PHASE2_E2631_PATCHES[@]}"; do
	src="${E2631_PATCH_DIR}/${patch}"
	if [[ ! -f "${src}" ]]; then
		echo "Error: required patch not found: ${src}" >&2
		exit 1
	fi
	cp -a "${src}" "${TARGET_PATCH_DIR}/${patch}"
	echo "Copied E2631 patch: ${patch}"
done

if [[ -d "${OVERLAY_DIR}" ]]; then
	cp -a "${OVERLAY_DIR}/." "${OPENWRT_DIR}/"
	echo "Applied overlay/ onto upstream/openwrt/."
else
	echo "Note: ${OVERLAY_DIR} does not exist yet; skipping overlay/ copy."
fi

IMAGE_MK="${TARGET_DIR}/image/Makefile"
if [[ -f "${TARGET_DIR}/image/Makefile.e1600" && -f "${IMAGE_MK}" ]]; then
	if ! grep -q 'Makefile\.e1600' "${IMAGE_MK}"; then
		sed -i 's|^$(eval $(call BuildImage))$|-include Makefile.e1600\n\n$(eval $(call BuildImage))|' "${IMAGE_MK}"
		echo "Hooked -include Makefile.e1600 into ${TARGET_REL}/image/Makefile."
	fi
fi
