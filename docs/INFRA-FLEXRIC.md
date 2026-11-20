# FlexRIC Installation Notes

**Date**: 2026-11-19  
**Purpose**: Near-RT RIC for EXP-12 (Near-RT RIC + xApp)

## Installation Summary

### REDLAB (10.42.0.1)
FlexRIC has been cloned and partially built:

- **Repository**: `~/R-D-Testbed/flexric`
- **Build directory**: `~/R-D-Testbed/flexric/build`
- **nearRT-RIC binary**: `~/R-D-Testbed/flexric/build/examples/ric/nearRT-RIC`
- **Service models installed**: `/usr/local/lib/flexric/`
  - `libkpm_sm.so` (E2SM-KPM v2.03)
  - `librc_sm.so` (E2SM-RC)
  - `libgtp_sm.so`, `libmac_sm.so`, `libpdcp_sm.so`, etc.
- **Config**: `~/R-D-Testbed/flexric/flexric.conf`

### Jetson Orin NX (10.42.0.3)
Attempted installation on Jetson (for GPU-accelerated xApp inference):

- **Repository**: `~/flexric` (cloned)
- **Build status**: ⚠️ CMake errors — libconfig detection failing
- **Issue**: CMake cannot find libconfig despite it being installed
- **Workaround**: Manual patching of CMakeLists.txt attempted but incomplete

## Status

| Item | REDLAB | Jetson |
|------|--------|--------|
| Clone | ✅ | ✅ |
| Build | ✅ 31% | ⚠️ CMake errors |
| Service models | ✅ installed | ❌ not built |
| nearRT-RIC binary | ✅ | ❌ |
| Runtime | ⚠️ Needs E2 agent | ❌ |

## nearRT-RIC Usage (REDLAB)

```bash
cd ~/R-D-Testbed/flexric/build/examples/ric
./nearRT-RIC -p /usr/local/lib/flexric/ -c ~/R-D-Testbed/flexric/flexric.conf
```

**Error**: `Assertion 'ran_func_id > 0 && "Reserved RAN function ID"' failed`  
**Reason**: nearRT-RIC requires an E2 agent (O-DU emulator) to connect before it can start.

## Next Steps for EXP-12

1. **Connect nearRT-RIC to an E2 agent** (O-DU emulator or OAI gNB with E2 support)
2. **Configure xApp deployment** (C/C++ or Python xApps)
3. **Test E2 interface** with O-RAN RAN
4. **Integrate with existing lab** (OAI gNB, Open5GS core)
5. **Alternative**: Fix Jetson build or use Docker container

## Dashboard Integration

FlexRIC status is accessible via:

- **Endpoint**: `GET http://10.42.0.2:30880/api/flexric`
- **Response**: JSON with `ric_status`, `ric_pids`, `config`, `e2_connections`, `xapps`
- **Also available**: Embedded in `/api/state` under `flexric` key

Example response:
```json
{
  "ric_status": "stopped",
  "ric_pids": [],
  "config": "/usr/local/etc/flexric/flexric.conf",
  "config_available": true,
  "e2_connections": [],
  "xapps": [],
  "timestamp": "2026-11-20T08:05:05Z"
}
```

## References

- FlexRIC: https://github.com/duranta-project/flexric
- O-RAN WG3 E2AP: https://www.o-ran.org/specifications
- E2SM-KPM v2.03, E2SM-RC v1.03
