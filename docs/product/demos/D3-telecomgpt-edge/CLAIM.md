# D3 — Claim sheet: TelecomGPT-R1 at the edge, reasoning over live KPIs

Status: **planned (claim agreed, not yet measured)** · Axis: **AI-on-RAN** · Owner: Redi · Date: 2026-11-18
Model: `KU-DFI/TelecomGPT-R1`, GGUF **Q3_K_M**, served by Ollama on the **Jetson Orin NX** (`10.42.0.3`), 100 % GPU,
`num_ctx 2048`, thinking disabled.

## Source

Capability demo, **no single external paper** is being translated here (`CLAIM.md` stage 1 deviation; recorded so the
record is honest). The measurable core is: can an edge-hosted telecom LLM diagnose a live 5G SA degradation and
recommend a correct, in-scope action, using only the testbed's own telemetry API?

## What the model is allowed to see

Two **unlabelled** snapshots (A and B) of the same documented subset, taken from the live dashboard API. The script
builds the subset deterministically and records it, so the exact prompt is reproducible:

| Field | Source |
|---|---|
| `radioMode`, `gnb`, `ran_ue`, `reg_subs`, `pdu_sessions` | `GET /api/state` + `GET /api/kpi` |
| `rsrp`, `cqi`, `mcsDl`, `blerDl`, `snrPucch`, `sinrUe` | `ran.ueStats[]` and `ran.ueChan` |

The prompt does not say which snapshot is baseline, what was changed, or which preset is active; the noise preset is
not in the payload. The model must compare A and B and name the metric that moved. Snapshot order is randomised per
repetition to remove positional bias.

## Claim

**C1 — Diagnosis.** In ≥ 2 of 3 repetitions, the model names a radio metric that **actually moved** between A and B
(the script knows the ground truth from the injected change), and attributes it to the downlink radio channel. Naming
a metric that stayed flat, or a core KPI, fails.

**C2 — Action.** In ≥ 2 of 3 repetitions, it recommends exactly one action from the allowed set, and that action
restores the baseline condition (i.e. `noise:off` or a lower-noise preset, not more noise).

**C3 — Latency.** Each answer completes within **120 s** wall clock at `max_tokens ≤ 320`, with
`finish_reason = stop` (not truncated with empty content).

**C4 — No fabrication.** Every numeric value quoted in the answer appears in the payload (rounding allowed);
no invented counter, NF name or 3GPP clause.

### Allowed action set (closed vocabulary, given in the prompt)

| Action | Mechanism | Verified endpoint |
|---|---|---|
| `noise:off` | DL AWGN −100 dB | `POST http://10.42.0.1:8092/noise` `{"preset":"off"}` |
| `noise:clean` / `noise:moderate` / `noise:poor` | −11 / −6.5 / −3 dB | same |
| `profile:bw-24` / `bw-51` / `bw-106` / `bw-273` | carrier profile | `POST http://10.42.0.1:8093/profile` |
| `rerun:speedtest-dl` | dashboard control target | `POST /api/control` (admin key) |

## Falsifiers

| Claim | Falsified if |
|---|---|
| C1 | it names a metric that did not change, or blames registration/session when all those KPIs are at target with 1 UE registered and 1 PDU session, or fails ≥ 2 of 3 reps |
| C2 | it proposes an action outside the set (e.g. "restart the AMF", "change the SIM"), proposes the wrong direction (more noise), or fails ≥ 2 of 3 reps |
| C3 | any answer exceeds 120 s, or returns empty `content` with `finish_reason=length` |
| C4 | any quoted number is absent from the payload |

## Measurement design

- **Per repetition:** confirm `noise off`, wait **15 s** for the filtered SINR to settle (measured: 18.7 dB right
  after off → 44.1 dB at +5 s → ~45 dB at +10 s, 2026-11-18), capture A, set `noise moderate` (−6.5 dB), wait 15 s,
  capture B, ask the model, restore `noise off`.
- **Repetitions:** 3 pairs, same prompt, `temperature` as served (0.7) and recorded in the log. A/B order is shuffled.
- **Traffic:** none needed. C1 uses radio metrics only; the rate KPIs are deliberately left out of the subset so the
  demo needs no speed test and stays a single change.
- **Restore:** noise `off`, UE re-checked, `preview` passes again after the run.

## PASS looks like

```
C1 diagnosis correct      PASS  3/3 pairs (>= 2/3 required)
C2 action in set/right    PASS  3/3 pairs (>= 2/3 required)
C3 latency                PASS  p95 <= 120 s, no truncation
C4 no fabrication         PASS  0 unsupported numbers in 3 answers
GATE D3 run               PASS
```

## Limits to state in the record and the narrative

RF simulator only, one cell, one UE; Q3_K_M at ~3.4 tok/s on a 16 GB Orin NX (13.3 GB model, ctx 2048); the model
sees a 15-minute KPI window, not raw PHY; "correct" is judged against the known injected change, so this tests
grounded diagnosis, not open-ended network autonomy.

## Assets used

| Asset | State 2026-11-18 |
|---|---|
| Dashboard API `/api/state`, `/api/kpi` | live, 17 KPIs |
| Noise relay `10.42.0.1:8092` | live, preset `off` |
| Profile relay `10.42.0.1:8093` | live, `bw-106` (baseline) |
| Grid relay `/api/grid/status` | available, but **T tracer off** → no live snapshot; not needed for C1-C4 |
| Jetson Ollama `10.42.0.3:11434` | `telecomgpt-r1:q3_k_m` 13.3 GB loaded |
| Second host `10.42.0.153:8080` (Q8_0) | available, **not used**: the demo must run on the edge (AI-on-RAN) |
