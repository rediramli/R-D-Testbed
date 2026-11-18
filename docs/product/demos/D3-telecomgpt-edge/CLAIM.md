# D3 — Claim sheet: TelecomGPT-R1 at the edge, reasoning over live KPIs

Status: **planned (claim agreed, not yet measured)** · Axis: **AI-on-RAN** · Owner: Redi · Date: 2026-11-18
Model: `KU-DFI/TelecomGPT-R1`, GGUF **Q3_K_M**, served by Ollama on the **Jetson Orin NX** (`10.42.0.3`), 100 % GPU,
`num_ctx 2048`, thinking disabled.

## Source

Capability demo, **no single external paper** is being translated here (`CLAIM.md` stage 1 deviation; recorded so the
record is honest). The measurable core is: can an edge-hosted telecom LLM diagnose a live 5G SA degradation and
recommend a correct, in-scope action, using only the testbed's own telemetry API?

## What the model is allowed to see

Exactly two read-only JSON documents, captured within 60 s of each other:

| Source | Content used |
|---|---|
| `GET http://10.42.0.2:30880/api/state` | `radioMode`, per-UE `ran.ueStats[]` (`rsrp`, `cqi`, `mcsDl`, `blerDl`, `snrPucch`), `ran.ueChan.sinrUe`, `ran2` (Prometheus-sourced CQI/MCS/BLER/goodput per RNTI), pod states |
| `GET http://10.42.0.2:30880/api/kpi` | 17 KPIs with TS 28.552/28.554 references: registration/auth/PDU/N4 success rates, `n3_dl`, `n3_ul`, `gnb`, `ran_ue`, `reg_subs`, `pdu_sessions`, `upf_sessions`, `pfcp_peers` |

No scenario label, no preset name, no baseline values are passed in the prompt. The noise preset is *not* included in
the payload; the model must infer the channel condition from the radio metrics.

## Claim

**C1 — Diagnosis.** In ≥ 2 of 3 repetitions per state, the model names the metric that actually moved between
baseline (noise `off`) and degraded (noise `moderate`) and attributes it to the downlink radio channel, not to the core.

**C2 — Action.** In the degraded state, in ≥ 2 of 3 repetitions, it recommends exactly one action from the allowed set
below, and the action restores the baseline condition (i.e. reduces noise, does not raise it).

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

- **Baseline:** noise `off`, profile `bw-106`, UE attached, one PDU session, no traffic running.
- **Degraded:** noise `moderate` (−6.5 dB), same everything else. One change only.
- **Runs:** 3 per state, 6 total, same prompt, `temperature` as served (0.7) and recorded in the log.
- **Traffic:** a short DL speed test before each capture so the rate KPIs are non-null (they are `null` in an idle
  window — verified 2026-11-18).
- **Restore:** noise `off`, no traffic, UE re-checked; `preview` must pass again.
- **Order:** baseline, degraded, restore — then repeat twice. One bench change at a time.

## PASS looks like

```
C1 diagnosis correct      PASS  5/6 (>= 4/6 required)
C2 action in set/right    PASS  5/6 (>= 4/6 required)
C3 latency                PASS  p95 <= 120 s, no truncation
C4 no fabrication         PASS  0 unsupported numbers in 6 answers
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
