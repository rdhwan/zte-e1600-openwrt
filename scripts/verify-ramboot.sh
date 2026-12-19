#!/usr/bin/env bash
set -euo pipefail

# Verify a ZTE ZXHN E1600 Phase 2 initramfs uImage-ramboot image.
# Usage: scripts/verify-ramboot.sh <path-to-uImage> [optional-rootfs-dir]

if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "Usage: $0 <path-to-uImage> [rootfs-dir]" >&2
    exit 1
fi

UIMAGE="$1"
ROOTFS_DIR="${2:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OPENWRT_DIR="${REPO_ROOT}/upstream/openwrt"
BIN_DIR="${OPENWRT_DIR}/bin/targets/sanechips/generic"

FAIL=0
pass() { echo "[PASS] $*"; }
fail() { echo "[FAIL] $*" >&2; FAIL=1; }

if [[ ! -f "${UIMAGE}" ]]; then
    echo "[FAIL] Image not found: ${UIMAGE}" >&2
    exit 1
fi

# Resolve mkimage (prefer OpenWrt staging_dir host tool if not in PATH)
MKIMAGE="$(command -v mkimage || true)"
if [[ -z "${MKIMAGE}" ]]; then
    MKIMAGE="$(find "${OPENWRT_DIR}/staging_dir" -maxdepth 4 -path '*/host/bin/mkimage' -type f 2>/dev/null | head -n 1 || true)"
fi
if [[ -z "${MKIMAGE}" ]]; then
    fail "mkimage not found in PATH or staging_dir"
else
    echo "=== mkimage -l ==="
    MKIMG_OUT="$("${MKIMAGE}" -l "${UIMAGE}")"
    echo "${MKIMG_OUT}"

    LOAD_ADDR="$(printf '%s\n' "${MKIMG_OUT}" | awk '/^Load Address:/ {print $3}')"
    ENTRY_PT="$(printf '%s\n' "${MKIMG_OUT}" | awk '/^Entry Point:/ {print $3}')"

    if [[ "${LOAD_ADDR}" == "48008000" && "${ENTRY_PT}" == "48008000" ]]; then
        pass "Load Address and Entry Point are both 48008000"
    else
        fail "Expected Load Address=48008000 and Entry Point=48008000, got Load=${LOAD_ADDR:-<empty>} Entry=${ENTRY_PT:-<empty>}"
    fi
fi

# Size check: > 1 MiB and < 48 MiB
IMG_SIZE="$(stat -c%s "${UIMAGE}")"
MIN_SIZE=$((1 * 1024 * 1024))
MAX_SIZE=$((48 * 1024 * 1024))
if (( IMG_SIZE > MIN_SIZE && IMG_SIZE < MAX_SIZE )); then
    pass "Image size ${IMG_SIZE} bytes is within (1 MiB, 48 MiB)"
else
    fail "Image size ${IMG_SIZE} bytes is outside safe bounds (1 MiB, 48 MiB)"
fi

# Soft-float ARMv7 check on busybox and nanddump
if [[ -z "${ROOTFS_DIR}" ]]; then
    ROOTFS_DIR="$(find "${OPENWRT_DIR}/staging_dir" "${OPENWRT_DIR}/build_dir" \
        -maxdepth 3 -type d -name 'root-sanechips' 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "${ROOTFS_DIR}" || ! -d "${ROOTFS_DIR}" ]]; then
    fail "Could not locate root-sanechips directory for readelf -A checks"
else
    echo "=== readelf -A (${ROOTFS_DIR}) ==="
    READELF="$(command -v readelf || true)"
    if [[ -z "${READELF}" ]]; then
        fail "readelf not found in PATH"
    else
        for rel in bin/busybox usr/sbin/nanddump sbin/nanddump usr/bin/nanddump; do
            BIN="${ROOTFS_DIR}/${rel}"
            if [[ ! -f "${BIN}" ]]; then
                continue
            fi
            ATTRS="$("${READELF}" -A "${BIN}")"
            echo "--- ${rel} ---"
            echo "${ATTRS}"
            if printf '%s\n' "${ATTRS}" | grep -qE 'Tag_ABI_VFP_args: VFP registers|Tag_FP_arch:|Tag_Advanced_SIMD_arch:'; then
                fail "${rel} is NOT pure soft-float ARMv7 (found VFP/FP/NEON tag)"
            else
                pass "${rel} is soft-float ARMv7 (no VFP_args/FP_arch/Advanced_SIMD_arch)"
            fi
        done
        if [[ ! -f "${ROOTFS_DIR}/bin/busybox" ]]; then
            fail "busybox not found at ${ROOTFS_DIR}/bin/busybox"
        fi
        if ! [[ -f "${ROOTFS_DIR}/usr/sbin/nanddump" || -f "${ROOTFS_DIR}/sbin/nanddump" || -f "${ROOTFS_DIR}/usr/bin/nanddump" ]]; then
            fail "nanddump not found in ${ROOTFS_DIR}"
        fi
    fi
fi

# DTB verification: all 8 MTD partitions read-only and usb@9100000 disabled
DTB="$(find "${OPENWRT_DIR}/build_dir/target-"* \( -name 'image-zx279128s-zte-zxhn-e1600.dtb' -o -name 'zx279128s-zte-zxhn-e1600.dtb' \) -type f 2>/dev/null | head -n 1 || true)"
DTC="$(command -v dtc || true)"
if [[ -z "${DTC}" ]]; then
    DTC="$(find "${OPENWRT_DIR}/build_dir/target-"* -path '*/scripts/dtc/dtc' -type f -executable 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "${DTB}" ]]; then
    fail "Could not locate built zx279128s-zte-zxhn-e1600.dtb"
elif [[ -z "${DTC}" ]]; then
    fail "Could not locate dtc to decompile ${DTB}"
else
    echo "=== DTB check (${DTB}) ==="
    python3 - "${DTC}" "${DTB}" <<'PY' || FAIL=1
import re
import subprocess
import sys

dtc, dtb = sys.argv[1], sys.argv[2]
dts = subprocess.check_output([dtc, "-I", "dtb", "-O", "dts", dtb], text=True, stderr=subprocess.DEVNULL)

# Parse partition@ nodes inside partitions { ... }
part_blocks = re.findall(r'(partition@[0-9a-fA-F]+\s*\{[^}]*\})', dts, re.S)
if len(part_blocks) != 8:
    print(f"[FAIL] Expected 8 MTD partitions in DTB, found {len(part_blocks)}", file=sys.stderr)
    sys.exit(1)

missing_ro = []
for blk in part_blocks:
    name = blk.split("{", 1)[0].strip()
    if not re.search(r'\bread-only\s*;', blk):
        missing_ro.append(name)

if missing_ro:
    print(f"[FAIL] MTD partitions missing read-only: {', '.join(missing_ro)}", file=sys.stderr)
    sys.exit(1)
print(f"[PASS] All {len(part_blocks)} MTD partitions are marked read-only")

# Check usb@9100000 is disabled
m = re.search(r'usb@9100000\s*\{([^}]*)\}', dts, re.S)
if not m:
    print("[FAIL] Node usb@9100000 not found in DTB", file=sys.stderr)
    sys.exit(1)
if not re.search(r'status\s*=\s*"disabled"\s*;', m.group(1)):
    print("[FAIL] usb@9100000 is NOT disabled in DTB", file=sys.stderr)
    sys.exit(1)
print('[PASS] usb@9100000 has status = "disabled"')
PY
fi

# Ensure bin/targets/sanechips/generic/ has NO sysupgrade or factory images
if [[ -d "${BIN_DIR}" ]]; then
    echo "=== ${BIN_DIR} contents ==="
    ls -la "${BIN_DIR}"
    BAD_IMGS="$(find "${BIN_DIR}" -maxdepth 1 -type f \( -iname '*sysupgrade*' -o -iname '*factory*' \) || true)"
    if [[ -n "${BAD_IMGS}" ]]; then
        fail "Found forbidden persistent flash image(s): ${BAD_IMGS}"
    else
        pass "No sysupgrade or factory flash images in bin/targets/sanechips/generic/"
    fi
else
    echo "[WARN] Output dir not found: ${BIN_DIR}"
fi

# Summary
SHA256="$(sha256sum "${UIMAGE}" | awk '{print $1}')"
echo "=== Summary ==="
echo "Path:   ${UIMAGE}"
echo "Bytes:  ${IMG_SIZE}"
echo "SHA256: ${SHA256}"

if (( FAIL != 0 )); then
    echo "VERIFICATION FAILED" >&2
    exit 1
fi
echo "VERIFICATION PASSED"
