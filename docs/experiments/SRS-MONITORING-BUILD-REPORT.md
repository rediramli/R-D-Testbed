# SRS Monitoring xApp - Build Report

**Date**: 2026-11-24  
**Status**: ✅ Source downloaded and analyzed  
**Source**: https://github.com/bubbleran/xapp_sdk

---

## 1. Download Summary

| Attribute | Value |
|-----------|-------|
| **Repository** | https://github.com/bubbleran/xapp_sdk |
| **Clone time** | 2026-11-24 11:54 |
| **Total files** | 4,397 files |
| **xApp source** | `src/dev/c/xapp_oran_llc_moni_srs.c` |
| **Lines of code** | 391 lines |
| **License** | AGPL-3.0-or-later |

---

## 2. xApp Overview

### 2.1 Purpose
This xApp enables **real-time monitoring of uplink Sounding Reference Signals (SRS)** through the O-RAN E2 interface using the **Low Layer Control (LLC) Service Model**.

### 2.2 Key Features
- ✅ O-RAN E2 interface compliant
- ✅ Real-time monitoring of physical-layer metrics
- ✅ Frequency-domain channel estimation visibility
- ✅ Extensible for AI/ML-driven optimization
- ✅ I/Q data export to text files for analysis

### 2.3 Use Cases
1. **Integrated Sensing and Communication (ISAC)** using uplink SRS
2. **Closed-loop autonomous RAN control** in multi-xApp architectures
3. **Real-time physical-layer monitoring** and network performance analytics

---

## 3. Code Analysis

### 3.1 Structure
```
xapp_oran_llc_moni_srs.c (391 lines)
├── gen_ev_trig()           # Event trigger generator
├── gen_rc_frmt_1()         # RAN Control format 1
├── gen_act_def()           # Action definition
├── on_demand_rc_sub()      # RC subscription
├── get_ran_ue_id()         # Extract RAN UE ID
├── cb_sm_rc()              # RC callback - handles UE info
├── write_iq_text()         # Write I/Q samples to file
├── cb_sm_llc()             # LLC callback - handles SRS data
├── gen_llc_sub()           # LLC subscription generator
└── main()                  # xApp entry point
```

### 3.2 Key Functions

#### `cb_sm_rc()` - RAN Control Callback
- Receives RIC INDICATION with UE context info
- Extracts `ran_ue_id` from UE list
- Selects first UE with valid RAN UE ID for monitoring
- Synchronizes with latch for multi-threading

#### `cb_sm_llc()` - Low Layer Control Callback
- Receives SRS measurements via LLC SM
- Parses I/Q samples from `raw_iq` buffer
- Writes I/Q data to text files:
  - `iq_srs_rx_ant{N}_symbol{M}_nbid{X}_ueid{Y}.txt`
  - `iq_srs_noise_*.txt` (noise samples)
  - `iq_srs_estimated_*.txt` (channel estimates)

#### `write_iq_text()`
- Exports complex I/Q samples to text format
- Format: `timestamp I Q` (one line per sample)
- 16-bit signed values for I and Q

### 3.3 Data Flow
```
1. E2 SETUP → RIC connects to E2 node
2. RC SUBSCRIPTION → Get UE list (ran_ue_id)
3. LLC SUBSCRIPTION → Subscribe to SRS measurements
4. RIC INDICATION → Receive SRS I/Q data
5. File output → Write I/Q samples to disk
```

### 3.4 Dependencies
- **FlexRIC SDK**: `e42_xapp_api.h`, `llc_sm_id.h`, `rc_sm_id.h`
- **Data structures**: `latch_cv_t`, `ue_id_e2sm_t`, `rc_sub_data_t`, `llc_sub_data_t`
- **E2AP**: E2AP v2.0 (E2AP_V2)
- **Service Models**: E2SM-RC (RAN Control), E2SM-LLC (Low Layer Control)

---

## 4. Build Status

| Step | Status | Notes |
|------|--------|-------|
| Source download | ✅ Complete | GitHub clone successful |
| Code review | ✅ Complete | 391 lines, well-structured |
| CMake configuration | ⏳ Pending | Need to configure with FlexRIC |
| Compilation | ⏳ Pending | Not yet attempted |
| Linking | ⏳ Pending | Requires FlexRIC libraries |
| Runtime test | ⏳ Pending | Requires E2 agent + RIC |

---

## 5. Next Steps

1. **Configure CMake** with FlexRIC SDK paths
2. **Build xApp** as shared library (`.so`)
3. **Test loading** into Near-RT RIC
4. **Run integration test** with E2 agent
5. **Validate I/Q output** files

---

## 6. References

- **Source**: https://github.com/bubbleran/xapp_sdk
- **TelcoFabric**: https://www.telcofabric.co/artifacts/07-xapp-oran-llc-srs-moni/
- **PRD**: `docs/product/PRD-SRS-MONITORING-XAPP.md`

---

*This build report will be updated as compilation and testing progresses.*