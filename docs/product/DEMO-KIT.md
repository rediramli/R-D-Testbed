# Demo Kit — template and definition of done

The unit of delivery of the AI RAN Native programme (PRD §6). One paper, one folder, one page in the dashboard.
This file is the template: copy the layout, fill the artefacts, run the checklist.

## Layout

```
docs/product/demos/<ID>/
  CLAIM.md        the paper's testable claim(s): metric, expected direction and size, falsifier
  NARRATIVE.md    one 3-minute script per persona (students, operators, vendors)
  KIT.md          the checklist below, filled in for this demo (links to every artefact)
infra/exp/<script>          reproduce script: preview / run / restore / check, machine-checkable PASS
docs/experiments/EXP-<n>.md record: results, findings, hypotheses, limits
docs/experiments/data/bench-<id>-<ts>/   raw + reduced data, >= 3 repetitions
docs/training/MOD-<n>.md    the module that teaches the concept
```

## Artefact checklist

| # | Artefact | Done when | Link |
|---|---|---|---|
| 1 | Claim sheet | Claim is measurable on this bench; falsifier is explicit | `CLAIM.md` |
| 2 | Reproduce script | `MODE=preview` passes every precondition; `MODE=run` ends in PASS; `MODE=restore` returns the baseline | `infra/exp/...` |
| 3 | Config | Every setting that affects the result is versioned in the repo | `infra/...` |
| 4 | Data | At least 3 repetitions, spread reported, not a single sample | `docs/experiments/data/...` |
| 5 | Dashboard view | Live view or documented export from the KPI pipeline | page + `/api/...` |
| 6 | Record | Results vs claim, findings, hypotheses marked as such, limits stated | `EXP-...md` |
| 7 | Narrative | Three persona scripts, each states the limits | `NARRATIVE.md` |
| 8 | Video | 60-90 s, shows the PASS run, no secrets in frame | link |
| 9 | Training link | Module + exercises | `MOD-...md` |
| 10 | PASS evidence | Gate output pasted or linked with timestamp | record |

## Gates (all must PASS before "Done")

1. Demo `run` → PASS.
2. `ran.sh check` → PASS.
3. `dash.sh check` → PASS.
4. `kpi.sh check` and `prom.sh check` → PASS.
5. Second person reproduces the PASS from a clean checkout.

A gate that cannot run (e.g. missing sudo) is reported as **SKIP with the reason**, never as PASS and never silently
dropped. A demo with a SKIP gate is "proven with a named gap", not "Done".

## Reproduction checklist (second person)

- [ ] Clean checkout of the branch, no local state assumed.
- [ ] `preview` reports every precondition and names what is missing.
- [ ] Bench is at baseline before the run (noise `off`, profile `bw-106`, no leftover traffic).
- [ ] `run` produces PASS, and the numbers in the log match the record within the stated spread.
- [ ] `restore` returns the bench to baseline; `preview` passes again afterwards.
- [ ] No secret appears in the log, the data files or the screen recording.

## Safety (non-negotiable)

RF simulator only, never over the air, never touch the USRP. No SIM keys, tokens or passwords in the repo, the data
or the video. One bench change at a time. Ask the owner before anything irreversible (deleting data, reconfiguring a
core NF, widening RBAC).
