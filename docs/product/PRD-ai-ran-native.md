# PRD — AI RAN Native: the paper-to-demo translation pipeline

Status: **draft for review** · Owner: Redi (FCT Lab) · Date: 2026-11-17 · Scope: the product, its flow and its operating
workflow.

This document defines the **product** of the FCT Lab for the AI RAN Native programme: not one experiment, but a
repeatable way to take a research paper that exists only in simulation and turn it into a working, measured,
presentable demo on our own testbed. Experiments (EXP-00..17) and training modules stay where they are; this PRD adds
the product layer above them.

## 1. Context and purpose

The lab (Future Communication Translation Lab) has built and **verified** a 5G SA testbed that runs entirely in
software (RF simulator / ZMQ, no over-the-air transmission):

| Host | Role | Software |
|---|---|---|
| REDLAB `10.42.0.1` | RAN + bench LAN gateway | OAI gNB + nrUE (rfsim), k3s, dashboard |
| P3 Tiny `10.42.0.2` | Core + dashboard + metrics | Open5GS 2.8.0 (k3s), Prometheus (30 days), iperf3 |
| Jetson Orin NX 16 GB `10.42.0.3` | MEC / AI | Ollama (LLM at the edge), edge inference, later RIC/agent |

On top of it the lab already owns the pieces an AI-RAN programme needs: the live resource-grid view (EXP-01b), the
controlled noise / SINR→CQI curve (EXP-00/0b), the bandwidth and capacity calibration (EXP-01), a second gNB on
OCUDU with E2 (KPM + RC) and O1 (EXP-16), an O-RAN SMO / O1 feasibility study (EXP-12a), a planned near-RT RIC with
xApps (EXP-12), and an AI multilink steering study fed by real maritime coverage (EXP-17).

The purpose of this product is to make that stack **legible to outsiders** by translating published, simulation-only
work into demos that run here and that anyone can reproduce from the repository.

## 2. The problem

1. **Papers stop at simulation.** A large share of AI-RAN / xApp / scheduler / steering papers are evaluated on
   traces, simulators or private data. A reader cannot see the claim survive a real 5G SA stack: attach, RRC, PDU
   session, GTP-U, MAC scheduling, HARQ.
2. **Demos are not reproducible.** Conference demos are usually a laptop and a video. Nobody can rerun them, so nobody
   can trust or extend them.
3. **The lab's work is invisible.** We have strong engineering (EXP-00..17, the dashboard, OCUDU, the Jetson), but it
   is organised as experiments for ourselves, not as products with a demo, a narrative and a reproducible artefact.
4. **The AI-RAN vocabulary is crowded and ambiguous.** "AI RAN" is used for at least four different things
   (AI-for-RAN, AI-on-RAN, AI-and-RAN, Data-for-AI). Without a fixed definition we cannot scope a demo.

## 3. Vision, goals, non-goals

**Vision.** FCT Lab is the lab that takes a concept off the page and makes it run on real open-source 5G — provably,
repeatably, and in front of an audience.

**Goals (this product).**

- G1. Define and operate a **paper → demo pipeline** that any lab member can follow.
- G2. Ship a **Demo Kit** per translated paper: script, config, data, dashboard view, record, narrative and a short
  video, all in the repo.
- G3. Make every demo **reproducible from a clean checkout** on the bench (a second person can rerun it and get PASS).
- G4. Hold one **PASS gate** per demo, in the same "scripted test with PASS output" style the experiments already use.
- G5. Cover both AI-RAN axes with at least one flagship demo each: **AI-for-RAN** and **AI-on-RAN**.

**Non-goals (for now).**

- No over-the-air transmission; no spectrum trial; no real USRP/X410 use.
- No new RAN vendor integration beyond what the testbed already has (OAI, OCUDU).
- No commercial SLA or scale testing; one gNB pair, one to three UEs.
- Not a general ML benchmark suite: we translate *telecom systems* claims, not generic LLM accuracy.
- The near-RT RIC productisation (multi-xApp marketplace) is downstream, not in this PRD.

## 4. What "AI RAN Native" means here

We adopt the **AI-RAN Alliance** taxonomy and commit to both axes:

| Axis | Meaning | On our bench | Candidate demo |
|---|---|---|---|
| **AI-for-RAN** | AI controls / optimises the RAN (radio, scheduler, energy, mobility) | O-RAN SMO (O1) + near-RT RIC (E2) + xApp/rApp; OAI telnet `o1`; OCUDU E2 KPM/RC | closed-loop xApp that acts on live KPIs (EXP-12 lineage) |
| **AI-on-RAN** | AI runs at the RAN edge, inside the operator domain | Jetson Orin NX as MEC; Ollama + TelecomGPT-R1; inference over live telemetry | LLM/edge agent that reasons over the testbed's own KPIs and grid (TelecomGPT-R1) |
| (out of scope now) | AI-and-RAN (shared compute), Data-for-AI (dataset/KPI exposure to the RIC) | partially covered by Prometheus + KPI pipeline | future |

A demo is "AI RAN Native" only if the AI is **in the loop of the running network** (reads live state and/or acts on
it), not a notebook that consumes an offline CSV.

## 5. Users and the three narratives

One demo, three narratives; the Demo Kit stores the facts once and the narrative per audience.

| Persona | What they need | Narrative |
|---|---|---|
| Students / researchers (primary) | Understand the concept, rerun it, extend it | "Here is the paper's claim, here is the measurement that tests it on a real stack, here is how to change one thing" (links to a training module) |
| Operators / investors | Why it matters commercially: capacity, outage time, O&M cost, energy | "This is the KPI before/after, in a controlled replay; here is the limit of the claim" |
| Vendors / industry | Interoperability, standards, integration effort | "This is O-RAN/3GPP-aligned (O1/E2/ATSSS), this is what it took to integrate, these are the open points" |

The demo must **state its limits** in every narrative (simulated channel, no OTA, one cell unless stated). Honesty is
part of the product.

## 6. The product: a Demo Kit per paper

The unit of delivery is a **Demo Kit** — a folder in the repo plus a dashboard page. Definition of done below.

| Artefact | What it is | Where |
|---|---|---|
| Claim sheet | The paper's testable claim(s), the metric, the expected direction and magnitude | `docs/product/demos/<id>/CLAIM.md` |
| Reproduce script | One script with `preview` / `run` / `restore` (and `check`) modes, PASS output | `infra/exp/` (reuse the experiment scripts) |
| Config | The exact gNB/UE/traffic/control settings, versioned | repo `infra/` |
| Data | Raw + reduced results from at least 3 repetitions | `docs/experiments/data/bench-<id>-<ts>/` |
| Dashboard view | The demo's live view (reuse/extend the Experiment page pattern) | dashboard page + API |
| Record | Results, findings, hypotheses, limits (the experiment record format) | `docs/experiments/EXP-<id>.md` |
| Narrative | 3-minute script for each persona; a 60-90 s video | `docs/product/demos/<id>/NARRATIVE.md` + video link |
| Training link | The module/exercises that teach the concept | `docs/training/MOD-*.md` |
| PASS evidence | The gate output pasted or linked (script, gates, timestamp) | record + CI/manual log |

A demo is **Done** when: the reproduce script PASSes from a clean checkout, the four regression gates still PASS, the
record is merged, the dashboard view works, and the narrative + video exist.

## 7. The flow (alur): paper to demo

Eight stages. Each stage has an input, an output and a gate; a stage cannot start before the previous gate passes.

```mermaid
flowchart LR
  P[1. Paper intake] --> C[2. Claim extraction]
  C --> M[3. Testbed mapping]
  M --> D[4. Measurement design]
  D --> I[5. Implementation]
  I --> G{6. PASS gate}
  G -- fail --> I
  G -- pass --> K[7. Demo Kit + dashboard]
  K --> S[8. Showcase + handover]
```

| # | Stage | Input | Output | Gate |
|---|---|---|---|---|
| 1 | Paper intake | A paper / blog / spec proposal | Issue: `demo-candidate`, why it matters, link, model of AI-RAN axis | Triaged by owner; owner approves one demo at a time |
| 2 | Claim extraction | The paper | `CLAIM.md`: claim, metric, expected direction & size, what would falsify it | Claim is measurable on this bench (not "needs 100 UEs") |
| 3 | Testbed mapping | Claim + asset inventory (Section 14) | The path: which cell, which control (noise, RIC, steering), which KPI source, which UE(s) | Every needed capability exists or has a named plan |
| 4 | Measurement design | Mapping | Baseline, one-change plan, repetitions (≥3), acceptance thresholds, safety review | Baseline agreed; safety checklist signed (rfsim, no secrets, no OTA) |
| 5 | Implementation | Measurement design | Experiment script (preview/run/restore), config, dashboard hook | `preview` passes all preconditions |
| 6 | PASS gate | Running bench | Scripted PASS run; the four regression gates green | **PASS** in the log; regression gates PASS |
| 7 | Demo Kit | PASS results | Record, data, dashboard view, narratives, video, training link | Kit checklist complete; a second person reproduces PASS |
| 8 | Showcase | Kit | Presentation (live or video) for the chosen persona; feedback logged | Audience feedback recorded; follow-ups become issues |

Rules carried over from the lab method: **one experiment at a time, one change at a time**, "proven" means a scripted
PASS, never claim a cause without evidence, docs and commit only after PASS.

## 8. The workflow (how we operate)

The workflow is the experiment lifecycle already used in the repo, extended with the demo artefacts.

### 8.1 Lifecycle and artefacts

| State | GitHub | Repo | Exit criterion |
|---|---|---|---|
| Candidate | Issue `demo-candidate` | — | owner picks it |
| Planned | Issue `demo` with the claim | `docs/product/demos/<id>/CLAIM.md` | claim + mapping approved |
| In progress | Draft PR on branch `demo/NN-name` | script, config, record draft | `preview` PASS |
| Proven | PR checks green | record + data committed | `run` PASS + 4 regression gates |
| Shipped | PR merged | Demo Kit complete, dashboard live | second-person reproduction PASS |
| Showcased | Issue closed with links | narrative + video | feedback captured |

### 8.2 Roles

| Role | Does | May not |
|---|---|---|
| Owner (Redi) | Picks demos, approves safety, merges, presents | — |
| Lab member / agent | Stages 2-6, writes script/record/KIT | merge, approve own safety, run irreversible/non-rfsim |
| Reviewer | Reproduces the PASS on the bench, reviews record honesty | — |
| Audience | Consumes narrative, gives feedback | — |

### 8.3 Gates (all must PASS before "Done")

1. Demo `run` mode → `PASS`.
2. RAN regression (`infra/ran/ran.sh check` style) → PASS.
3. Dashboard control regression (`dash.sh check`) → PASS.
4. KPI / Prometheus regression (`kpi.sh check`, `prom.sh check`) → PASS.
5. Reproduction by a second person from a clean checkout → PASS.

### 8.4 Safety and secrets (non-negotiable)

- RF simulator / ZMQ only. Never remove `--rfsim`, never touch the USRP, never transmit.
- No secrets (SIM K/OPc, dashboard key, tokens, private keys) in the repo or in demos; redact logs.
- Ask before irreversible actions: deleting data/history, reconfiguring core NFs, widening RBAC.
- One bench change at a time; restore the baseline at the end of every run (`MODE=restore`/`MODE=off`).

## 9. Functional requirements

- FR-1. The pipeline shall define a Demo Kit template and a repo layout for it.
- FR-2. Every demo shall ship a reproduce script with `preview`/`run`/`restore` and machine-checkable PASS.
- FR-3. Every demo shall record ≥3 repetitions and report the spread, not single samples.
- FR-4. Every demo shall expose a live dashboard view or a documented export (CSV/JSON) from the KPI pipeline.
- FR-5. The pipeline shall enforce the AI-RAN axis classification (for-RAN / on-RAN / other) on intake.
- FR-6. The pipeline shall keep the four regression gates green as part of "Done".
- FR-7. A second person shall reproduce a shipped demo from a clean checkout using only the repo.
- FR-8. Each demo shall state its limits (simulated channel, one cell, no OTA) in the record and narrative.
- FR-9. Demos shall reuse existing assets (scripts, data, dashboard, training modules) rather than fork them.
- FR-10. AI-on-RAN demos shall run on the Jetson (or a documented equivalent) and consume live testbed telemetry,
  not a static file.

## 10. Non-functional requirements

- Reproducibility: pinned images/versions; scripts idempotent; `restore` returns the baseline.
- Time budget: a demo (stages 2-6) fits one to three working sessions; a demo runs in ≤15 minutes on the bench.
- Safety: rfsim-only, firewall-gated control/tracer ports, secrets on machines only.
- Cost: prefers existing hardware (REDLAB/P3 Tiny/Jetson); no new cloud spend.
- Docs: English in the repo; Indonesian for owner communication.
- Observability: every demo's results land in Prometheus/CSV with a stable name.

## 11. Success metrics

| Metric | Target (first 6 months) |
|---|---|
| Demos shipped with a complete Demo Kit | ≥3 (at least one AI-for-RAN, one AI-on-RAN) |
| Time from approved claim to PASS | ≤3 sessions median |
| Reproduction success by a second person | 100 % of shipped demos |
| Regression gates green at ship | 100 % |
| Audience reach | ≥1 live demo per persona narrative; feedback forms filled |
| Paper→demo lead time | decreasing trend across the first 3 demos |

## 12. Risks and mitigations

| Risk | Likelihood | Mitigation |
|---|---|---|
| Paper claim needs hardware/scale we do not have | Medium | Claim extraction gate; reframe to the measurable core (steering/RAN layer, not the radio channel) |
| Demo becomes a one-off, not reproducible | High | Demo Kit template + second-person reproduction gate |
| AI-on-RAN LLM too slow on Orin NX | Medium | Quantized GGUF (Q4/Q3), small context, cache; measure tok/s and state it |
| RIC/xApp toolchain churn (FlexRIC/O-RAN SC) | Medium | Pin versions; fall back to OCUDU E2 or the OAI O1 adapter |
| Bench time contention (one bench) | Medium | One demo in progress at a time; schedule runs; `Live`/replay modes for showcasing |
| Secret leakage in logs/demos | Low | Log redaction, review checklist, no secrets in repo |
| Scope creep into a "platform" | High | This PRD's non-goals; features only when a demo needs them |

## 13. Roadmap (first wave)

| # | Demo | Axis | Basis | First PASS looks like |
|---|---|---|---|---|
| D1 | Closed-loop xApp/rApp on live KPI (e.g. steer MCS/PRB or bandwidth on a KPI threshold) | AI-for-RAN | EXP-12a → EXP-12, O1 adapter / OCUDU E2 | RIC/rApp acts on live KPI; before/after KPI with 3 reps; PASS gate |
| D2 | AI steering for multilink (ship) over two cells, vs ATSSS static and multipath | AI-for-RAN (above RAN) | EXP-17 | 110/110 steps replay, outage-time and goodput vs baselines |
| D3 | TelecomGPT-R1 at the edge: reason over the testbed's own KPIs/grid, recommend an action | AI-on-RAN | Jetson + Ollama + KPI/grid APIs | LLM reads live KPI, produces a grounded recommendation; latency measured |

Enablers (built once, reused): the Demo Kit template, the "demo" issue template, the dashboard demo page pattern, the
second-person reproduction checklist, and a short "how to translate a paper" guide.

## 14. Appendix: asset inventory (what we can already lean on)

| Asset | State | Used by |
|---|---|---|
| Verified 5G SA testbed (REDLAB + P3 Tiny) | 5× PASS stages | all demos |
| Dashboard + KPI + Prometheus (30 d) | live | all demos |
| Noise presets + SINR→CQI curve (EXP-00/0b) | measured | D1, replay |
| Bandwidth/capacity calibration (EXP-01) | measured | D1, D3 |
| Live resource grid via T tracer (EXP-01b) | measured; dashboard page built | D3, teaching |
| OCUDU second gNB with E2 (KPM/RC) + O1 (EXP-16) | live on tiny | D1, D2 |
| O-RAN SMO / O1 feasibility (EXP-12a) | studied | D1 |
| Near-RT RIC + xApp (EXP-12) | planned | D1 |
| Maritime multilink + AI steering (EXP-17) | plan + M1/M2 PASS | D2 |
| Jetson Orin NX (MEC/AI) + Ollama + TelecomGPT-R1 | being provisioned | D3 |
| Training modules 0, 1, 1b | ready | students |
| Regression gates (ran/dash/kpi/prom) | in use | every ship |

References: [experiments](../experiments/README.md), [training](../training/README.md), [labs](../labs/README.md),
AI-RAN Alliance taxonomy, EXP-12a, EXP-16, EXP-17.
