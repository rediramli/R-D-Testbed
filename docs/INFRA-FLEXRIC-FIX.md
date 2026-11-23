# FlexRIC E2 Agent Fix

**Date**: 2026-11-23  
**Issue**: E2 agent emulator crashed with segmentation fault  
**Status**: ✅ FIXED

## Problem

The E2 agent emulator (`emu_agent_gnb`) was crashing with a segmentation fault during plugin loading. The root cause was in `src/agent/plugin_agent.c` at line 301, where `sm->info.id()` was being called on a NULL or invalid `sm` pointer.

### Stack Trace
```
#0  0x0000000000000000 in ?? ()
#1  0x000055555558f491 in load_plugin_ag (...) at plugin_agent.c:301
    ran_func_id = 22028
```

## Root Cause

The `load_plugin_ag()` function in `plugin_agent.c` was not checking if:
1. The plugin's `sm_agent_t` pointer was NULL after loading
2. The `sm->info.id` function pointer was valid before calling it

This caused a segmentation fault when loading service models that returned NULL or had invalid function tables.

## Solution

Added defensive checks in `src/agent/plugin_agent.c`:

```c
sm_agent_t* (*fp)(sm_io_ag_ran_t);
fp = dlsym(handle, symbol_so);
check_dl_error();
if (fp == NULL) {
  fprintf(stderr, "Warning: Could not find symbol '%s' in %s, skipping\n", symbol_so, path);
  dlclose(handle);
  return;
}
sm_agent_t* sm = fp(p->io);
if (sm == NULL) {
  fprintf(stderr, "Warning: Plugin %s returned NULL sm_agent_t, skipping\n", path);
  dlclose(handle);
  return;
}
sm->handle = handle; 
assert(sm != NULL);
// Check if sm->info is valid before calling id()
if (sm->info.id == NULL) {
  fprintf(stderr, "Warning: Plugin %s has invalid info.id function, skipping\n", path);
  dlclose(handle);
  return;
}
const uint16_t ran_func_id = sm->info.id();
if (ran_func_id == 0) {
  fprintf(stderr, "Warning: Plugin %s has invalid ran_func_id=0, skipping\n", path);
  dlclose(handle);
  return;
}
```

## Test Results

### Before Fix
```
Segmentation fault (core dumped)
```

### After Fix
```
[E2 AGENT]: Initializing ... 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/librlc_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/libtc_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/libkpm_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/libpdcp_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/libmac_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/librc_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/libslice_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/libgtp_sm.so 
[E2 AGENT]: Opening plugin from path = /home/redi/flexric-local/libccc_sm.so 
[CCC SM Agent]: Initialized with JSON-based encoding
[E2-AGENT]: E2 SETUP-REQUEST tx 
[E2-AGENT]: E2 SETUP RESPONSE rx
[E2-AGENT]: Transaction ID E2 SETUP-REQUEST 0 E2 SETUP-RESPONSE 0 
Signal 15 caught.
The E2 agent run SUCCESSFULLY
```

## nearRT-RIC Test

```
[NEAR-RIC]: Initializing 
[NEAR-RIC]: Loading SM ID = 143 with def = RLC_STATS_V0 
[NEAR-RIC]: Loading SM ID = 146 with def = TC_STATS_V0 
[NEAR-RIC]: Loading SM ID = 2 with def = ORAN-E2SM-KPM 
[NEAR-RIC]: Loading SM ID = 144 with def = PDCP_STATS_V0 
[NEAR-RIC]: Loading SM ID = 142 with def = MAC_STATS_V0 
[NEAR-RIC]: Loading SM ID = 3 with def = ORAN-E2SM-RC 
[NEAR-RIC]: Loading SM ID = 145 with def = SLICE_STATS_V0 
[NEAR-RIC]: Loading SM ID = 148 with def = GTP_STATS_V0 
[NEAR-RIC]: Loading SM ID = 4 with def = ORAN-E2SM-CCC 
[iApp]: Initializing ... 
[iApp]: nearRT-RIC IP Address = 127.0.0.1, PORT = 36424
[NEAR-RIC]: Initializing Task Manager with 2 threads 
Signal 15 caught.
The nearRT-RIC run SUCCESSFULLY
```

## Files Modified

- `flexric/src/agent/plugin_agent.c` — Added NULL checks and error handling

## Next Steps

1. Commit the fix to the FlexRIC repository
2. Submit a patch to the FlexRIC maintainers
3. Test E2 communication between nearRT-RIC and E2 agent
4. Deploy xApps and test RIC services

---
*This fix resolves the E2 agent crash and enables E2 interface testing for EXP-12.*