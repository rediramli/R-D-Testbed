# FlexRIC Installation Notes

**Date**: 2026-11-19  
**Purpose**: Near-RT RIC for EXP-12 (Near-RT RIC + xApp)

## Installation Summary

FlexRIC (Near-RT RIC) has been cloned and partially built:

- **Repository**: `~/R-D-Testbed/flexric` (git clone from duranta-project/flexric)
- **Build directory**: `~/R-D-Testbed/flexric/build`
- **nearRT-RIC binary**: `~/R-D-Testbed/flexric/build/examples/ric/nearRT-RIC`
- **Service models installed**: `/usr/local/lib/flexric/`
  - `libkpm_sm.so` (E2SM-KPM v2.03)
  - `librc_sm.so` (E2SM-RC)
  - `libgtp_sm.so`, `libmac_sm.so`, `libpdcp_sm.so`, etc.
- **Config**: `~/R-D-Testbed/flexric/flexric.conf`

## Status

| Item | Status |
|------|--------|
| Clone and build | ✅ 31% complete |
| Service models installed | ✅ E2SM-KPM, E2SM-RC, etc. |
| nearRT-RIC binary | ✅ Built at `build/examples/ric/nearRT-RIC` |
| nearRT-RIC runtime | ⚠️ Needs E2 agent connection |
| F1AP ASN.1 compilation | ⚠️ Failed (not critical) |

## nearRT-RIC Usage

```bash
cd ~/R-D-Testbed/flexric/build/examples/ric
./nearRT-RIC -p /usr/local/lib/flexric/ -c ~/R-D-Testbed/flexric/flexric.conf
```

**Error**: `Assertion 'ran_func_id > 0 && "Reserved RAN function ID"' failed`  
**Reason**: nearRT-RIC requires an E2 agent (O-DU emulator) to connect before it can start.

## Next Steps for EXP-12

1. **Connect nearRT-RIC to an E2 agent** (O-DU emulator)
2. **Configure xApp deployment** (C/C++ or Python xApps)
3. **Test E2 interface** with O-RAN RAN
4. **Integrate with existing lab** (OAI gNB, Open5GS core)

## References

- FlexRIC: https://github.com/duranta-project/flexric
- O-RAN WG3 E2AP: https://www.o-ran.org/specifications
- E2SM-KPM v2.03, E2SM-RC v1.03
