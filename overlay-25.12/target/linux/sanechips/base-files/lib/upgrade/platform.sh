#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# sysupgrade platform glue for the ZTE ZXHN E1600 dual-slot image.
# Adapted from Zlion-Y/zte-e2631-openwrt (lib/upgrade/platform.sh) on 2026-12-20.
#
# Accepts the FACTORY-format package (.bin); e1600-fwslot skips bad blocks
# matching cspboot and stock /bin/fw_flashing.
#
# Upgrades rewrite the RUNNING slot in place only after e1600-fwslot
# upgrade-check proves the other slot holds an intact stock fallback.

. /lib/functions.sh

E1600_FWSLOT="$(command -v e1600-fwslot 2>/dev/null)"
[ -n "$E1600_FWSLOT" ] || E1600_FWSLOT=/usr/sbin/e1600-fwslot

RAMFS_COPY_BIN="$E1600_FWSLOT"

# sha256 prefix of the 16-byte ZTE outer magic:
# 99999999 44444444 55555555 aaaaaaaa
E1600_MAGIC_SHA=3d25b5b9bf4079c6760449611963b6f1

platform_check_image() {
	case "$1" in
	*.bin)
		if [ "$(dd if="$1" bs=16 count=1 2>/dev/null | sha256sum | cut -c1-32)" != "$E1600_MAGIC_SHA" ]; then
			echo "Invalid image: no E1600 factory magic"
			return 1
		fi
		if ! "$E1600_FWSLOT" check "$1" >/dev/null 2>&1; then
			echo "e1600-fwslot check rejected this image"
			return 1
		fi
		if ! "$E1600_FWSLOT" upgrade-check; then
			echo "in-place upgrade prerequisites not met (see above)"
			return 1
		fi
		return 0
		;;
	*)
		echo "This board upgrades with the factory-format .bin"
		return 1
		;;
	esac
}

platform_do_upgrade() {
	if ! "$E1600_FWSLOT" upgrade-check; then
		v "upgrade prerequisites not met - nothing was written"
		exit 1
	fi
	if ! "$E1600_FWSLOT" upgrade "$1"; then
		v "flash failed - the OpenWrt slot may be incomplete; check the serial log before retrying"
		exit 1
	fi
}

platform_copy_config() {
	true
}
