#!/usr/bin/env bash
set -euo pipefail

# Verify a ZTE ZXHN E1600 initramfs uImage-ramboot image.
# Usage: [OPENWRT_DIR=upstream/openwrt-25.12] scripts/verify-ramboot.sh <path-to-uImage> [optional-rootfs-dir]

if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "Usage: [OPENWRT_DIR=<dir>] $0 <path-to-uImage> [rootfs-dir]" >&2
    exit 1
fi

UIMAGE="$1"
ROOTFS_DIR="${2:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OPENWRT_DIR="${OPENWRT_DIR:-${REPO_ROOT}/upstream/openwrt}"
if [[ "${OPENWRT_DIR}" != /* ]]; then
    OPENWRT_DIR="${REPO_ROOT}/${OPENWRT_DIR}"
fi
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

# Direct appended FDT extraction & verification from <uImage>
DTC="$(command -v dtc || true)"
if [[ -z "${DTC}" ]]; then
    DTC="$(find "${OPENWRT_DIR}/build_dir/target-"* -path '*/scripts/dtc/dtc' -type f -executable 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "${DTC}" ]]; then
    fail "Could not locate dtc to decompile appended FDT from ${UIMAGE}"
else
    echo "=== Direct appended FDT check (${UIMAGE}) ==="
    python3 - "${DTC}" "${UIMAGE}" "${OPENWRT_DIR}" <<'PY' || FAIL=1
import glob
import os
import re
import struct
import subprocess
import sys

dtc, uimage_path, openwrt_dir = sys.argv[1], sys.argv[2], sys.argv[3]

with open(uimage_path, "rb") as f:
    data = f.read()

# Find the last valid FDT (magic 0xd00dfeed, version == 17, valid totalsize)
FDT_MAGIC = b"\xd0\x0d\xfe\xed"
fdt_bytes = None
fdt_offset = None
pos = data.rfind(FDT_MAGIC)
while pos != -1:
    if pos + 40 <= len(data):
        magic, totalsize, off_dt_struct, off_dt_strings, off_mem_rsvmap, version, last_comp_version = struct.unpack_from(">IIIIIII", data, pos)
        if (
            magic == 0xd00dfeed
            and version == 17
            and 40 <= totalsize <= len(data) - pos
            and off_dt_struct < totalsize
            and off_dt_strings < totalsize
            and off_mem_rsvmap < totalsize
        ):
            fdt_bytes = data[pos : pos + totalsize]
            fdt_offset = pos
            break
    pos = data.rfind(FDT_MAGIC, 0, pos)

if fdt_bytes is None:
    print(f"[FAIL] No valid appended FDT found inside {uimage_path}", file=sys.stderr)
    sys.exit(1)
print(f"[PASS] Extracted appended FDT at offset 0x{fdt_offset:x} ({len(fdt_bytes)} bytes)")

proc = subprocess.run(
    [dtc, "-I", "dtb", "-O", "dts", "-q"],
    input=fdt_bytes,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    check=False,
)
if proc.returncode != 0:
    print(f"[FAIL] dtc failed to decompile appended FDT: {proc.stderr.decode(errors='replace')}", file=sys.stderr)
    sys.exit(1)
dts = proc.stdout.decode("utf-8", errors="replace")


def parse_dts_tree(text):
    """Minimal brace-depth DTS node parser returning nested dicts of properties and children."""
    root = {"_name": "/", "_props": [], "_children": []}
    stack = [root]
    buf = []
    i = 0
    n = len(text)
    in_str = False
    while i < n:
        ch = text[i]
        if in_str:
            buf.append(ch)
            if ch == "\\" and i + 1 < n:
                i += 1
                buf.append(text[i])
            elif ch == '"':
                in_str = False
        elif ch == '"':
            in_str = True
            buf.append(ch)
        elif ch == "{":
            name = "".join(buf).strip()
            buf.clear()
            node = {"_name": name, "_props": [], "_children": []}
            stack[-1]["_children"].append(node)
            stack.append(node)
        elif ch == "}":
            buf.clear()
            if len(stack) > 1:
                stack.pop()
        elif ch == ";":
            stmt = "".join(buf).strip()
            buf.clear()
            if stmt:
                stack[-1]["_props"].append(stmt)
        else:
            buf.append(ch)
        i += 1
    return root


def find_nodes(node, predicate):
    matches = []
    if predicate(node):
        matches.append(node)
    for child in node["_children"]:
        matches.extend(find_nodes(child, predicate))
    return matches


def prop_has(node, pattern):
    return any(re.search(pattern, p) for p in node["_props"])


def parse_reg_u32(node):
    for p in node["_props"]:
        m = re.match(r'^reg\s*=\s*<([^>]+)>$', p)
        if m:
            vals = [int(tok, 16) for tok in m.group(1).split()]
            if len(vals) >= 2:
                return vals[0], vals[1]
    return None


tree = parse_dts_tree(dts)

# 1. All 8 MTD partitions marked read-only and spanning exact 0x00000000..0x08000000 contiguously
part_nodes = find_nodes(tree, lambda n: re.match(r'^partition@[0-9a-fA-F]+$', n["_name"]))
if len(part_nodes) != 8:
    print(f"[FAIL] Expected 8 MTD partitions in appended FDT, found {len(part_nodes)}", file=sys.stderr)
    sys.exit(1)

missing_ro = []
ranges = []
for node in part_nodes:
    if not prop_has(node, r'^read-only$'):
        missing_ro.append(node["_name"])
    reg = parse_reg_u32(node)
    if reg is None:
        print(f"[FAIL] Could not parse reg for {node['_name']}", file=sys.stderr)
        sys.exit(1)
    ranges.append((reg[0], reg[0] + reg[1], node["_name"]))

if missing_ro:
    print(f"[FAIL] MTD partitions missing read-only: {', '.join(missing_ro)}", file=sys.stderr)
    sys.exit(1)

ranges.sort(key=lambda r: r[0])
expected_start = 0x00000000
for start, end, name in ranges:
    if start != expected_start:
        print(
            f"[FAIL] MTD partition discontinuity at {name}: expected 0x{expected_start:08x}, got 0x{start:08x}",
            file=sys.stderr,
        )
        sys.exit(1)
    expected_start = end

if expected_start != 0x08000000:
    print(
        f"[FAIL] MTD partitions end at 0x{expected_start:08x}, expected 0x08000000 (128 MiB)",
        file=sys.stderr,
    )
    sys.exit(1)
print("[PASS] All 8 MTD partitions are marked read-only and span 0x00000000..0x08000000 contiguously")

# 2. usb@9100000 has status = "disabled"
usb_nodes = find_nodes(tree, lambda n: n["_name"] == "usb@9100000")
if len(usb_nodes) != 1:
    print(f"[FAIL] Expected 1 usb@9100000 node in appended FDT, found {len(usb_nodes)}", file=sys.stderr)
    sys.exit(1)
if not prop_has(usb_nodes[0], r'^status\s*=\s*"disabled"$'):
    print('[FAIL] usb@9100000 is NOT status = "disabled" in appended FDT', file=sys.stderr)
    sys.exit(1)
print('[PASS] usb@9100000 has status = "disabled"')

# 3. cache-controller@c00000 has zte,l2c-io-read-lock;
l2c_nodes = find_nodes(tree, lambda n: n["_name"] == "cache-controller@c00000")
if len(l2c_nodes) != 1:
    print(f"[FAIL] Expected 1 cache-controller@c00000 node in appended FDT, found {len(l2c_nodes)}", file=sys.stderr)
    sys.exit(1)
if not prop_has(l2c_nodes[0], r'^zte,l2c-io-read-lock$'):
    print("[FAIL] cache-controller@c00000 is missing zte,l2c-io-read-lock; in appended FDT", file=sys.stderr)
    sys.exit(1)
print("[PASS] cache-controller@c00000 has zte,l2c-io-read-lock")

# 4. ACP safety invariant: dma-coherent requires acp@a20000 and zx279128s_acp_init in vmlinux
coherent_nodes = find_nodes(tree, lambda n: prop_has(n, r'^dma-coherent$'))
if coherent_nodes:
    coherent_names = ", ".join(n["_name"] for n in coherent_nodes)
    acp_nodes = find_nodes(tree, lambda n: n["_name"] == "acp@a20000")
    if len(acp_nodes) != 1 or not prop_has(acp_nodes[0], r'^compatible\s*=\s*"zte,zx279128s-acp"$'):
        print(
            f"[FAIL] Appended FDT has dma-coherent ({coherent_names}) without acp@a20000 (compatible = \"zte,zx279128s-acp\")",
            file=sys.stderr,
        )
        sys.exit(1)
    vmlinux_matches = sorted(
        glob.glob(os.path.join(openwrt_dir, "build_dir", "target-*", "linux-sanechips_generic", "linux-6.18.*", "vmlinux"))
    )
    if not vmlinux_matches:
        print(
            f"[FAIL] Appended FDT has dma-coherent ({coherent_names}) but no linux-6.18.*/vmlinux found under {openwrt_dir}/build_dir to verify zx279128s_acp_init",
            file=sys.stderr,
        )
        sys.exit(1)
    vmlinux = vmlinux_matches[0]
    has_acp_sym = False
    nm_proc = subprocess.run(["nm", vmlinux], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=False)
    if nm_proc.returncode == 0:
        has_acp_sym = bool(re.search(rb'\bzx279128s_acp_init\b', nm_proc.stdout))
    if not has_acp_sym:
        str_proc = subprocess.run(["strings", vmlinux], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=False)
        if str_proc.returncode == 0:
            has_acp_sym = b"ACP window on" in str_proc.stdout
    if not has_acp_sym:
        print(
            f"[FAIL] Appended FDT has dma-coherent ({coherent_names}) but {vmlinux} lacks zx279128s_acp_init / 'ACP window on'",
            file=sys.stderr,
        )
        sys.exit(1)
    print(f"[PASS] ACP safety invariant: dma-coherent ({coherent_names}) paired with acp@a20000 and zx279128s_acp_init in {vmlinux}")
else:
    print("[PASS] No dma-coherent nodes in appended FDT (non-coherent mode)")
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
