#!/usr/bin/env bash
set -euo pipefail

# Verify ZTE ZXHN E1600 Phase 4 persistent factory.bin + phase4-initramfs.uImage
# Usage: [OPENWRT_DIR=upstream/openwrt-25.12] scripts/verify-phase4-images.sh <factory.bin> <phase4-initramfs.uImage> [optional-rootfs-dir]

if [[ $# -lt 2 || $# -gt 3 ]]; then
    echo "Usage: [OPENWRT_DIR=<dir>] $0 <factory.bin> <phase4-initramfs.uImage> [rootfs-dir]" >&2
    exit 1
fi

FACTORY="$1"
UIMAGE="$2"
ROOTFS_DIR="${3:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OPENWRT_DIR="${OPENWRT_DIR:-${REPO_ROOT}/upstream/openwrt-25.12}"
if [[ "${OPENWRT_DIR}" != /* ]]; then
    OPENWRT_DIR="${REPO_ROOT}/${OPENWRT_DIR}"
fi
BIN_DIR="${OPENWRT_DIR}/bin/targets/sanechips/generic"

FAIL=0
pass() { echo "[PASS] $*"; }
fail() { echo "[FAIL] $*" >&2; FAIL=1; }

for f in "${FACTORY}" "${UIMAGE}"; do
    if [[ ! -f "$f" ]]; then
        echo "[FAIL] File not found: $f" >&2
        exit 1
    fi
done

MKIMAGE="$(command -v mkimage || true)"
if [[ -z "${MKIMAGE}" ]]; then
    MKIMAGE="$(find "${OPENWRT_DIR}/staging_dir" -maxdepth 4 -path '*/host/bin/mkimage' -type f 2>/dev/null | head -n 1 || true)"
fi
DTC="$(command -v dtc || true)"
if [[ -z "${DTC}" ]]; then
    DTC="$(find "${OPENWRT_DIR}/build_dir/target-"* -path '*/scripts/dtc/dtc' -type f -executable 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "${MKIMAGE}" ]]; then
    fail "mkimage not found in PATH or staging_dir"
fi
if [[ -z "${DTC}" ]]; then
    fail "dtc not found in PATH or build_dir"
fi

echo "=== 1. factory.bin header, CRCs, layout & flash uImage ==="
TMP_K="$(mktemp /tmp/e1600-verify-k.XXXXXX)"
trap 'rm -f "${TMP_K}"' EXIT

python3 - "${FACTORY}" "${TMP_K}" <<'PY' || FAIL=1
import struct, sys, zlib

factory_path, out_k = sys.argv[1], sys.argv[2]
data = open(factory_path, "rb").read()
OUTER = 0x14
VER_HDR = 0x200
MARKER = 32
BLOCK = 0x20000
OUTER_MAGIC = bytes.fromhex("999999994444444455555555aaaaaaaa")
INNER_MAGIC = bytes.fromhex("333333336666666699999999cccccccc")
SLOT_MARKER = bytes.fromhex("33333333cccccccc88888888dddddddd") + b"\xff" * 16

ok = True
def check(cond, msg):
    global ok
    if cond:
        print(f"[PASS] {msg}")
    else:
        print(f"[FAIL] {msg}", file=sys.stderr)
        ok = False

check(len(data) == OUTER + VER_HDR + 0x1400000, f"factory.bin size = {len(data):#x} (expected {OUTER + VER_HDR + 0x1400000:#x})")
check(data[:16] == OUTER_MAGIC, "outer magic OK")
hdr_ofs = struct.unpack_from("<I", data, 0x10)[0]
check(hdr_ofs == 0, f"hdr_ofs = {hdr_ofs:#x} (expected 0x0)")

hdr = data[OUTER:OUTER + VER_HDR]
u32 = lambda off: struct.unpack_from("<I", hdr, off)[0]
cstr = lambda off, n: hdr[off:off+n].split(b"\0", 1)[0].decode("latin1")

check(hdr[0xf4:0x104] == INNER_MAGIC, "inner magic OK")
crc1 = zlib.crc32(hdr[:0xa4]) & 0xffffffff
crc2 = zlib.crc32(hdr[:0x1fc]) & 0xffffffff
check(crc1 == u32(0xa4), f"CRC1 OK ({crc1:#x})")
check(crc2 == u32(0x1fc), f"CRC2 OK ({crc2:#x})")

key1, key2 = u32(0x08), u32(0x0c)
product = cstr(0x6c, 52)
hw = cstr(0x110, 16)
version = cstr(0x10, 32)
slottab = struct.unpack_from("<IIII", hdr, 0x1e0)
boot_incl = u32(0x8c)
body_size = u32(0x30)
k_size = u32(0x34)
k_off = u32(0x38)
k_crc = u32(0x3c)
r_size = u32(0x40)
r_off = u32(0x44)
r_crc = u32(0x48)
serial = u32(0x1f4)

check(key1 == 0x241 and key2 == 0x1, f"key1={key1:#x} key2={key2:#x}")
check(product == "ZXHN ZE1600 V1.0.0", f"product={product!r}")
check(hw == "V1.0.1", f"hw={hw!r}")
check(version.startswith("OpenWrt"), f"version={version!r} serial={serial}")
check(slottab == (0x700000, 0x2300000, 0x2300000, 0x3f00000), f"slotTab={[hex(x) for x in slottab]}")
check(boot_incl == 0, f"bootIncl={boot_incl}")
check(body_size == 0x1400000, f"bodySize={body_size:#x}")
check(k_size == 0x3fffe0, f"kSize={k_size:#x}")
check(k_off == OUTER + VER_HDR + MARKER, f"kFileOff={k_off:#x}")
check(r_off == 0x400214, f"rFileOff={r_off:#x}")
check(data[OUTER + VER_HDR:OUTER + VER_HDR + MARKER] == SLOT_MARKER, "32B slot marker OK")

k_bytes = data[k_off:k_off + k_size]
r_bytes = data[r_off:r_off + r_size]
check((zlib.crc32(k_bytes) & 0xffffffff) == k_crc, f"kCrc OK ({k_crc:#x})")
check((zlib.crc32(r_bytes) & 0xffffffff) == r_crc, f"rCrc OK ({r_crc:#x})")
check(r_bytes[:4] == b"hsqs", f"SquashFS magic OK ({r_bytes[:4]!r})")

overlay_free = 0x1000000 - r_size
check(r_size <= 0x1000000 and overlay_free >= 8 * 1024 * 1024,
      f"SquashFS extent={r_size:#x} ({r_size/1048576:.2f} MiB), rootfs_data overlay free={overlay_free:#x} ({overlay_free/1048576:.2f} MiB >= 8 MiB)")

open(out_k, "wb").write(k_bytes)
if not ok:
    sys.exit(1)
PY

if [[ -n "${MKIMAGE}" && -s "${TMP_K}" ]]; then
    MK_F="$("${MKIMAGE}" -l "${TMP_K}")"
    echo "${MK_F}"
    LOAD_F="$(printf '%s\n' "${MK_F}" | awk '/^Load Address:/ {print $3}')"
    ENTRY_F="$(printf '%s\n' "${MK_F}" | awk '/^Entry Point:/ {print $3}')"
    if [[ "${LOAD_F}" == "40008000" && "${ENTRY_F}" == "40008000" ]]; then
        pass "factory.bin flash uImage Load/Entry = 40008000"
    else
        fail "factory.bin flash uImage Load/Entry mismatch: Load=${LOAD_F} Entry=${ENTRY_F} (expected 40008000)"
    fi
fi

echo "=== 2. phase4-initramfs.uImage Load/Entry ==="
if [[ -n "${MKIMAGE}" ]]; then
    MK_R="$("${MKIMAGE}" -l "${UIMAGE}")"
    echo "${MK_R}"
    LOAD_R="$(printf '%s\n' "${MK_R}" | awk '/^Load Address:/ {print $3}')"
    ENTRY_R="$(printf '%s\n' "${MK_R}" | awk '/^Entry Point:/ {print $3}')"
    if [[ "${LOAD_R}" == "48008000" && "${ENTRY_R}" == "48008000" ]]; then
        pass "phase4-initramfs.uImage Load/Entry = 48008000"
    else
        fail "phase4-initramfs.uImage Load/Entry mismatch: Load=${LOAD_R} Entry=${ENTRY_R} (expected 48008000)"
    fi
fi

echo "=== 3. Embedded FDT checks (factory.bin kernel & phase4-initramfs.uImage) ==="
check_fdt() {
    local label="$1"
    local img="$2"
    python3 - "${DTC}" "${img}" "${OPENWRT_DIR}" "${label}" <<'PY'
import glob, os, re, struct, subprocess, sys

dtc, path, openwrt_dir, label = sys.argv[1:5]
data = open(path, "rb").read()
FDT_MAGIC = b"\xd0\x0d\xfe\xed"
fdt_bytes = None
pos = data.rfind(FDT_MAGIC)
while pos != -1:
    if pos + 40 <= len(data):
        magic, totalsize, off_s, off_str, off_rsv, ver, _ = struct.unpack_from(">IIIIIII", data, pos)
        if magic == 0xd00dfeed and ver == 17 and 40 <= totalsize <= len(data) - pos and off_s < totalsize and off_str < totalsize and off_rsv < totalsize:
            fdt_bytes = data[pos:pos + totalsize]
            break
    pos = data.rfind(FDT_MAGIC, 0, pos)

if fdt_bytes is None:
    print(f"[FAIL] {label}: no valid appended FDT found", file=sys.stderr)
    sys.exit(1)

proc = subprocess.run([dtc, "-I", "dtb", "-O", "dts", "-q"], input=fdt_bytes, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
if proc.returncode != 0:
    print(f"[FAIL] {label}: dtc failed: {proc.stderr.decode(errors='replace')}", file=sys.stderr)
    sys.exit(1)
dts = proc.stdout.decode("utf-8", errors="replace")

def parse_tree(text):
    root = {"_name": "/", "_props": [], "_children": []}
    stack = [root]
    buf = []
    in_str = False
    i = 0
    while i < len(text):
        ch = text[i]
        if in_str:
            buf.append(ch)
            if ch == "\\" and i + 1 < len(text):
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

def find_nodes(node, pred):
    res = [node] if pred(node) else []
    for c in node["_children"]:
        res.extend(find_nodes(c, pred))
    return res

def prop_has(node, pat):
    return any(re.search(pat, p) for p in node["_props"])

def prop_label(node):
    for p in node["_props"]:
        m = re.match(r'^label\s*=\s*"([^"]+)"$', p)
        if m:
            return m.group(1)
    return ""

ok = True
def check(cond, msg):
    global ok
    if cond:
        print(f"[PASS] {label}: {msg}")
    else:
        print(f"[FAIL] {label}: {msg}", file=sys.stderr)
        ok = False

tree = parse_tree(dts)

# Read-only critical partitions
must_ro = {"Bootloader", "tag", "wifi", "usercfg", "defcfg", "slot1-header"}
part_nodes = find_nodes(tree, lambda n: re.match(r'^partition@[0-9a-fA-F]+$', n["_name"]))
by_label = {prop_label(n): n for n in part_nodes}
for lbl in sorted(must_ro):
    n = by_label.get(lbl)
    check(n is not None and prop_has(n, r'^read-only$'), f"partition {lbl!r} present and read-only")

# slotpart parser
parts_nodes = find_nodes(tree, lambda n: n["_name"] == "partitions")
check(len(parts_nodes) == 1 and prop_has(parts_nodes[0], r'^compatible\s*=\s*"zte,zx279128s-slotpart"$'),
      'partitions compatible = "zte,zx279128s-slotpart"')

# volatile bad-block range
flash_nodes = find_nodes(tree, lambda n: n["_name"] == "flash@0")
check(len(flash_nodes) == 1 and prop_has(flash_nodes[0], r'^zte,volatile-bad-block-range\s*=\s*<0x3f00000\s+0x2f00000>$'),
      "zte,volatile-bad-block-range = <0x3f00000 0x2f00000>")

# usb disabled
usb_nodes = find_nodes(tree, lambda n: n["_name"] == "usb@9100000")
check(len(usb_nodes) == 1 and prop_has(usb_nodes[0], r'^status\s*=\s*"disabled"$'),
      'usb@9100000 status = "disabled"')

# l2c io read lock
l2c_nodes = find_nodes(tree, lambda n: n["_name"] == "cache-controller@c00000")
check(len(l2c_nodes) == 1 and prop_has(l2c_nodes[0], r'^zte,l2c-io-read-lock$'),
      "cache-controller@c00000 has zte,l2c-io-read-lock")

# ACP invariant: dma-coherent ONLY on pcie0/pcie1/idm
coh = find_nodes(tree, lambda n: prop_has(n, r'^dma-coherent$'))
coh_names = sorted(n["_name"] for n in coh)
allowed = {"idm", "pcie@30000000", "pcie@30001000", "pcie0", "pcie1"}
check(len(coh_names) == 3 and all(n in allowed or n.startswith("pcie") for n in coh_names),
      f"dma-coherent nodes = {coh_names}")
acp_nodes = find_nodes(tree, lambda n: n["_name"] == "acp@a20000")
check(len(acp_nodes) == 1 and prop_has(acp_nodes[0], r'^compatible\s*=\s*"zte,zx279128s-acp"$'),
      'acp@a20000 compatible = "zte,zx279128s-acp"')

vmlinux_list = sorted(glob.glob(os.path.join(openwrt_dir, "build_dir", "target-*", "linux-sanechips_generic", "linux-6.18.*", "vmlinux")))
has_acp = False
if vmlinux_list:
    nm = subprocess.run(["nm", vmlinux_list[0]], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    has_acp = bool(re.search(rb'\bzx279128s_acp_init\b', nm.stdout))
check(has_acp, f"zx279128s_acp_init present in {vmlinux_list[0] if vmlinux_list else '<missing>'}")

if not ok:
    sys.exit(1)
PY
}

if [[ -n "${DTC}" ]]; then
    check_fdt "factory.bin" "${TMP_K}" || FAIL=1
    check_fdt "phase4-initramfs.uImage" "${UIMAGE}" || FAIL=1
fi

echo "=== 4. Soft-float ARMv7 readelf -A checks ==="
if [[ -z "${ROOTFS_DIR}" ]]; then
    ROOTFS_DIR="$(find "${OPENWRT_DIR}/staging_dir" "${OPENWRT_DIR}/build_dir" \
        -maxdepth 3 -type d -name 'root-sanechips' 2>/dev/null | head -n 1 || true)"
fi
if [[ -z "${ROOTFS_DIR}" || ! -d "${ROOTFS_DIR}" ]]; then
    fail "Could not locate root-sanechips directory"
else
    for rel in bin/busybox usr/sbin/nanddump usr/sbin/e1600-fwslot usr/sbin/ethtool; do
        BIN="${ROOTFS_DIR}/${rel}"
        if [[ ! -f "${BIN}" ]]; then
            fail "Missing expected binary: ${BIN}"
            continue
        fi
        ATTRS="$(readelf -A "${BIN}")"
        if printf '%s\n' "${ATTRS}" | grep -qE 'Tag_ABI_VFP_args: VFP registers|Tag_FP_arch:|Tag_Advanced_SIMD_arch:'; then
            fail "${rel} is NOT pure soft-float ARMv7"
        else
            pass "${rel} is soft-float ARMv7"
        fi
    done
fi

echo "=== 5. Kernel vermagic consistency in packages.adb ==="
ADB_FILE="${BIN_DIR}/packages/packages.adb"
if [[ -f "${ADB_FILE}" ]]; then
    python3 - "${ADB_FILE}" <<'PY' || FAIL=1
import re, sys, zlib
raw = open(sys.argv[1], "rb").read()
# packages.adb is zlib/gzip/raw stream in APK v3; decompress if gzip or adb header
text = None
if raw[:2] == b"\x1f\x8b":
    text = zlib.decompress(raw, 16 + zlib.MAX_WBITS).decode("latin1", errors="ignore")
elif raw[:4] == b"ADBd":
    # Try skipping adb header (raw DEFLATE or plain bytes)
    text = raw.decode("latin1", errors="ignore")
    for off in (4, 8, 12, 16):
        try:
            d = zlib.decompress(raw[off:], -zlib.MAX_WBITS)
            if b"kernel" in d:
                text = d.decode("latin1", errors="ignore")
                break
        except Exception:
            pass
else:
    text = raw.decode("latin1", errors="ignore")

vermagics = sorted(set(re.findall(r'6\.18\.\d+~[0-9a-f]{32}', text)))
if len(vermagics) == 1:
    print(f"[PASS] Single consistent kernel vermagic in packages.adb: {vermagics[0]}")
elif len(vermagics) == 0:
    print("[FAIL] No kernel vermagic found in packages.adb", file=sys.stderr)
    sys.exit(1)
else:
    print(f"[FAIL] Multiple kernel vermagics in packages.adb: {vermagics}", file=sys.stderr)
    sys.exit(1)
PY
else
    fail "Missing ${ADB_FILE}"
fi

echo "=== 6. Summary ==="
for f in "${FACTORY}" "${UIMAGE}"; do
    SZ="$(stat -c%s "$f")"
    HASH="$(sha256sum "$f" | awk '{print $1}')"
    echo "  $f  ${SZ} bytes  sha256=${HASH}"
done

if (( FAIL != 0 )); then
    echo "VERIFICATION FAILED" >&2
    exit 1
fi
echo "VERIFICATION PASSED"
