# Live sysupgrade (CLI/LuCI) & Stock CTCC Web UI Upgrade Validation

## Goal
Validate OpenWrt CLI/LuCI sysupgrade with config preservation and trial/commit rollback, plus test direct Stock CTCC Web UI factory.bin upgrade if confirmed safe by M1 cspd audit.

## Implementation Plan
1. Test OpenWrt sysupgrade from CLI/LuCI upgrading slot1 in place while preserving config and keeping stock slot0 intact.
2. Verify e1600-trial/e1600-commit rollback mechanism.
3. If M1 cspd audit confirmed compatibility, test direct Stock CTCC Web UI upload of factory.bin from stock slot0 with UART safety net.

## Todos
- [x] [build] Validate OpenWrt CLI/LuCI sysupgrade with config preservation on slot1
- [x] [build] Validate direct Stock CTCC Web UI factory.bin upgrade (if confirmed by M1 cspd audit)
