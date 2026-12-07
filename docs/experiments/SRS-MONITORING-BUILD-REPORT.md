# SRS Monitoring xApp (BubbleRAN SDK): build report

**Date**: 2026-12-02 (build), corrected 2026-12-03
**Status**: blocked. The xApp builds, but the bench gNB has no E2SM-LLC, so it cannot receive SRS data.

## Summary

| Item | Status |
|------|--------|
| Build of `xapp_oran_llc_moni_srs` (BubbleRAN `xapp_sdk`, AGPL-3.0) | Done: 24 MB ELF x86-64 |
| Copy to the core host (tiny, 10.42.0.2) `~/flexric/` | Done, but not usable there (below) |
| Run against the bench RIC | Blocked |

## Why it cannot run on the bench (checked 2026-12-03)

- The xApp subscribes to **E2SM-LLC** (`SM_LLC_ID`, `LLC_STATS_V1_0`) for SRS I/Q per antenna and symbol, after an
  **E2SM-RC report style 5** (on demand) to find the UE. The bench gNB (OAI 2026.w40) carries the FlexRIC agent at
  `d7a71285`, whose service models are KPM, RC, MAC, RLC, PDCP, GTP, SLICE and TC. There is no LLC.
- SRS is not configured on the bench either: `do_SRS` is not set in `gnb.yaml` (default `none`). See Experiment 1b,
  Finding 9: the last UL symbol carries PUCCH, not SRS.
- The RIC (Experiment 12) runs on REDLAB next to the gNB, not on tiny. The copied config points to `127.0.0.1` on tiny,
  and its `sm_dir` (`/usr/local/lib/flexric/`) does not exist there.
- The `srs_monitoring:` block in the copied config is not read by the xApp (it reads only `xapp:`); the xApp writes
  `iq_srs_*.txt` files into its working directory.

## Ways forward

1. E2SM-SRS from EURECOM/OAI (arXiv 2511.19233): SRS channel estimates over E2 to FlexRIC; check whether it is in
   OAI mainline and for which version.
2. Patch the bench OAI/FlexRIC with BubbleRAN's E2SM-LLC: large, and leaves the tested OAI 2026.w40.
3. Without E2: switch on SRS (`do_SRS: periodic`, gNB restart) and read it from the T tracer grid (Experiment 1b).

## Build

```bash
cd xapp_sdk && mkdir -p build && cd build
cmake .. -DCMAKE_BUILD_TYPE=Release
make xapp_oran_llc_moni_srs -j$(nproc)
```

Links `libe42_xapp.a` (prebuilt in the SDK, FlexRIC E42 client), `-lconfig -lpthread -lm -lsctp -ldl`.
