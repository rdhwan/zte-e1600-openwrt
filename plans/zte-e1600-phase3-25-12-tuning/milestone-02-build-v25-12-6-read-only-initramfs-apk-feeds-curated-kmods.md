# Build v25.12.6 Read-Only initramfs, apk Feeds & Curated kmods

## Goal
Build a verified read-only v25.12.6 + Linux 6.18.55 initramfs uImage-ramboot with LuCI, clean /etc/apk/repositories.d/ config, 11 baked-in (=y) kmods, and 23 installable (=m) kmods in target apk packages.

## Implementation Plan
1. Create reproducible overlay sync for v25.12.6 and configure /etc/apk/repositories.d/ to use official 25.12.6 arm_cortex-a9 feeds while skipping the 404 upstream targets/sanechips/generic/packages/.
2. Author configs/e1600-phase3-25.12-initramfs.diffconfig with LuCI, 11 baked-in (=y) kmods, and 23 installable (=m) kmods (100% read-only MTD, IMAGES :=, soft-float cortex-a9).
3. Compile v25.12.6 initramfs uImage-ramboot + target apk kmod repo and verify with scripts/verify-ramboot.sh.

## Todos
- [ ] [build] Configure /etc/apk/repositories.d/ and v25.12.6 overlay sync script
- [ ] [build] Author configs/e1600-phase3-25.12-initramfs.diffconfig with LuCI and all 34 curated kmods
- [ ] [build] Build v25.12.6 + 6.18.55 initramfs uImage-ramboot + kmod packages and pass verify-ramboot.sh
