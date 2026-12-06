# D1 — Claim sheet: Closed-loop xApp on live KPI

Status: **planned** · Axis: **AI-for-RAN** · Owner: Redi · Date: 2026-11-19

## Source

Built on top of `exp01-bandwidth.sh` — which already demonstrates bandwidth change (24/51/106 PRB) with capacity measurement. D1 adds:
- **Live KPI monitoring** (DL goodput or SINR)
- **Decision logic**: if KPI < threshold → take action
- **Closed-loop verification**: measure before, act, measure after

## What the system does

1. **Measure**: read live KPI (e.g., DL goodput from dashboard `/api/kpi` or SINR from `/api/state`)
2. **Decide**: if KPI < threshold, trigger action (e.g., reduce noise from `moderate` to `off`, or switch bandwidth)
3. **Act**: execute the action via relay (`POST /noise` or bandwidth change)
4. **Verify**: measure KPI again, confirm improvement

## Claim

**C1 — Detection.** In ≥ 2 of 3 repetitions, the system correctly detects when KPI falls below threshold.

**C2 — Action.** In ≥ 2 of 3 repetitions, the system takes the correct action (from a closed set) that improves the KPI.

**C3 — Improvement.** In ≥ 2 of 3 repetitions, the KPI after action is measurably better than before (e.g., goodput ↑, SINR ↑).

**C4 — Latency.** The full loop (measure → decide → act → verify) completes within **60 seconds** per repetition.

### Allowed actions (closed vocabulary)

| Action | Mechanism | Verified endpoint |
|---|---|---|
| `noise:off` | DL AWGN −100 dB | `POST http://10.42.0.1:8092/noise` |
| `noise:clean` | −11 dB | same |
| `profile:bw-51` / `bw-106` | carrier profile | `POST http://10.42.0.1:8093/profile` |

## Falsifiers

| Claim | Falsified if |
|---|---|
| C1 | system does not detect KPI below threshold (no action taken when it should) |
| C2 | action is outside the allowed set, or action makes KPI worse |
| C3 | KPI after ≤ KPI before (no improvement) |
| C4 | any loop exceeds 60 s |

## Measurement design

- **Baseline**: noise `off`, profile `bw-106`, UE attached, one PDU session
- **Degraded**: inject noise `moderate` (−6.5 dB) → KPI drops
- **Action**: system detects low KPI, applies `noise:off` (or bandwidth change)
- **Verify**: KPI recovers to near-baseline
- **Repetitions**: 3 pairs
- **KPI**: DL goodput (from `/api/kpi` `n3_dl`) OR SINR (`sinrUe` from `/api/state`)

## PASS looks like

```
C1 detection           PASS  3/3 (>= 2/3 required)
C2 correct action      PASS  3/3 (>= 2/3 required)
C3 KPI improvement     PASS  3/3 (>= 2/3 required)
C4 latency <= 60s      PASS  3/3
GATE D1 run            PASS
```

## Limits to state

- RF simulator only (no OTA)
- One cell, one UE
- KPI threshold is fixed (not learned)
- Action set is closed (no open-ended decisions)
- This is a **deterministic closed-loop**, not a learning system

## Assets used

| Asset | State 2026-11-19 |
|---|---|
| Dashboard `/api/state`, `/api/kpi` | live |
| Noise relay `10.42.0.1:8092` | live |
| Profile relay `10.42.0.1:8093` | live |
| `exp01-bandwidth.sh` | existing (can be reused for bandwidth actions) |
