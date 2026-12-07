# Experiment 16: Simulated RAN for xApp development (ns-O-RAN + FlexRIC)

Status: **closed loop done** 2026-12-03, dashboard runs 2026-12-04, on the GPU PC (vigneshPC, 10.42.0.92), not on the bench. Nothing is
transmitted; the RAN is an ns-3 simulation.

## Why
xApps for the bench (Experiment 12 and the xApp follow-ups of Experiments 0, 1b and 15) need many runs with many
cells and UEs, and a wrong control message must not disturb the bench. The bench has one gNB and one UE. ns-O-RAN
simulates several cells and many UEs and talks real E2 to a real FlexRIC, so an xApp can be developed and trained
there, then validated on the OAI bench (sim-to-real). This experiment checks that the simulator and its sample xApps
run on our hardware.

## Summary
| Question | Answer |
|---|---|
| Does ns-O-RAN run on our hardware? | Yes, on vigneshPC (Core Ultra 9 285H, 16 cores, 62 GB, Ubuntu 24.04), CPU only, built in the home directory without sudo |
| Does a full E2 closed loop work? | Yes: 5 simulated gNBs set up E2, the xApp subscribes to KPM on all 5, hands UE 6 from cell 2 to cell 3 and switches cell 2 off with RC; 6 CONTROL ACKs |
| How fast? | Slower than real time: 20 simulated seconds did not finish in 240 s wall with KPM reports every 0.1 s from 5 nodes |
| Can the bench RIC be used? | No: ns-O-RAN speaks E2AP v1.01, the bench FlexRIC (`d7a71285`) E2AP v3. It needs its own RIC build (below) |
| Does it disturb the other users of vigneshPC? | No GPU use (Sionna not used); all three processes at nice 10; about 2 GB disk for sources and build |

## Setup
Everything is under `~/ric-taap/` of user `fssd` on vigneshPC.

| Part | Version | Notes |
|---|---|---|
| [ns-O-RAN-flexric](https://github.com/Orange-OpenSource/ns-O-RAN-flexric) (Orange, RIC-TaaP) | `1398bb8` | submodules: `e2sim-kpmv3` `732d647`, `mmwave-LENA-oran` `3b4c4f10` (ns-3.42), `oran-interface` `95fba5a`, `src/nr` `35eeab6` |
| FlexRIC | `f56d4487` (branch `oie-ric-taap-xapps`) | E2AP v1.01, KPM v3.00, RC v1.03, CCC v6.00 |
| Compiler | gcc 13.3, cmake 3.28 | |

System packages (installed by the lab admin, the only sudo step):
`libsctp-dev libboost-dev swig libpcre2-dev libconfig-dev libxml2-dev libsqlite3-dev libcurl4-openssl-dev nlohmann-json3-dev`.

Build (no sudo; `P=~/ric-taap/prefix`):

```bash
# asn1c: copy of the one FlexRIC uses on REDLAB (~/.local/asn1c); bin/asn1c is a wrapper that runs
# asn1c.real -S <dir>/../share/asn1c "$@"
cd ~/ric-taap/flexric && mkdir -p build && cd build
cmake .. -DE2AP_VERSION=E2AP_V1 -DKPM_VERSION=KPM_V3_00 -DCMAKE_BUILD_TYPE=Release \
  -DASN1C_EXEC=$HOME/ric-taap/asn1c/bin/asn1c
make -j8 nearRT-RIC xapp_es_with_cell_util xapp_kpm_rc_Enhanced xapp_rf_reconfiguration
# service-model .so files copied to ~/ric-taap/run/sm/; run/flexric.conf: NEAR_RIC_IP = 127.0.0.1, DB_DIR = /tmp/

# e2sim into the home prefix instead of /usr/local
cd ~/ric-taap/ns-O-RAN-flexric/e2sim-kpmv3/e2sim && mkdir -p build && cd build
cmake .. -DDEV_PKG=1 -DLOG_LEVEL=2 -DCMAKE_INSTALL_PREFIX=$P -DCMAKE_INSTALL_LIBDIR=lib && make -j8 install

# ns-3 with the O-RAN module
cd ~/ric-taap/ns-O-RAN-flexric/mmwave-LENA-oran
export CPLUS_INCLUDE_PATH=$P/include/e2sim:$P/include C_INCLUDE_PATH=$P/include/e2sim:$P/include \
  LIBRARY_PATH=$P/lib LD_LIBRARY_PATH=$P/lib
./ns3 configure --build-profile=optimized --disable-examples --disable-tests && ./ns3 build
```

Pitfalls met on the way: the recursive submodule clone fails on a broken nested submodule in `e2sim` (initialise the
top level and `mmwave-LENA-oran` only); FlexRIC needs `ASN1C_EXEC` set explicitly once cmake has cached it as
NOTFOUND; ns-3 needs `$P/include` as well as `$P/include/e2sim` (for `e2sim/e2sm_ccc.hpp`).

Built scenarios: `Energy_saving_with_cell_utilization_scenario`, `Energy_Saving_with_load_balancing_scenario`,
`scenario-zero`, `scenario-zero-with_parallel_loging`.

## Method
[`infra/exp/exp16-nsoran-es.sh`](../../infra/exp/exp16-nsoran-es.sh) (copied to `~/ric-taap/run/`) starts, at nice 10:

1. `nearRT-RIC` on 127.0.0.1;
2. the ns-3 scenario `Energy_saving_with_cell_utilization` (`--simTime`, `--indicationPeriodicity`);
3. the Orange xApp `xapp_es_with_cell_util`.

The xApp subscribes to KPM on every E2 node and keeps per-UE SINR of the serving and neighbour cells (5 reports per
decision). When a cell meets its switch-off condition it picks, for each UE there, the neighbour with the best SINR
(at least -10 dB), sends an RC handover control, then an RC control that switches the cell off.
The script waits for the simulation or the wall-clock limit, stops the three processes by PID, and gives PASS when
every E2 node was subscribed and at least one handover and one switch-off were sent and acknowledged.

## Runs
| Run | simTime, report period | Result |
|---|---|---|
| [20261203T104701Z](data/nsoran-es-20261203T104701Z/) | 20 s, 0.1 s | Closed loop: 5 E2 setups, 5 KPM subscriptions; UE 6 handed from cell 2 (SINR 6 dB) to cell 3 (5 dB; cell 5 at -6 dB not chosen); cell 2 switched off; 6 CONTROL ACKs. Stopped at 240 s wall before the simulation ended. Run with the earlier script, whose cleanup left the xApp running (fixed: PID-based cleanup) |
| [20261204T033621Z](data/nsoran-es-20261204T033621Z/) | 20 s, 0.5 s | **PASS** with `exp16-nsoran-es.sh`: 5 E2 setups, 5 subscriptions, 1 handover, 1 switch-off, 6 CONTROL ACKs. Still stopped at 300 s wall before the simulation ended. The xApp ignores SIGTERM and is stopped by the script's SIGKILL; no process left |
| 20261204T044109Z (on vigneshPC) | 5 s, 0.1 s | **PASS**, first run with its own directory: ns-3 finished 5 s in 405 s wall (81x slower than real time). UE 6 handed to cell 3 at 1.62 s, cell 2 off at 1.70 s. The mock data of the dashboard page |
| 20261204T093923Z (on vigneshPC) | 5 s, 0.1 s (`es-5s`) | **PASS**, first run started from the dashboard, 458 s wall. KPM subscriptions at 0.2 s sim (13 s wall); cell 2 marked for shutdown at 1.2 s (103 s wall), target not yet chosen (fewer than 5 neighbour SINR reports); at 1.6 s (133 s wall) target cell 3 (5 dB; cell 5 at -3.2 dB), handover of UE 6 and switch-off of cell 2; ns-3 handover at 1.61 s, cell 2 off at 1.70 s. Power of the NR cells 7950 -> 6654 model units (-16 %), DL throughput 85.7 -> 82.7 Mbit/s (-3.5 %), cell 3 PRB use 57 -> 65 % with 7 UEs (averages over 0.3-1.6 s and 1.8-4.9 s) |
| 20261204T095117Z (on vigneshPC) | 5 s, 0.1 s (`es-5s`) | **PASS**, 417 s wall, from the dashboard: the same decisions at the same simulated times as 093923Z, but other KPIs after them: power -20 %, DL throughput -11 % |
| 20261206T081742Z (on vigneshPC) | 5 s, 0.1 s (`es-5s`) | **PASS**, 412 s wall, started by hand with the preset's settings and followed by the relay: the same decisions and times again (marked 1.2 s, controls 1.6 s, handover 1.62 s, off 1.70 s); power -21 %, DL throughput -11 % |

## Dashboard page
Experiments, 16 on the dashboard shows a run live or replays a finished one:

- a map of the cells (switched-off cells dashed) and the UEs in the colour of their serving cell;
- what the xApp did, on the simulated time axis: E2 setup, KPM subscriptions, its decisions, the RC controls, the ACKs,
  and from ns-3 the completed handover and the cell switch-off;
- per cell at the time shown: state, UEs, DL PRB use, DL throughput (PDCP PDU volume per report, read as bytes),
  power from the scenario's energy model; charts of these over time and the UEs' serving SINR;
- Start/Stop of fixed presets (`es-5s`, `es-10s`) for the lecturer (admin password), one run at a time.

How it is connected: [`sim-relay.py`](../../sim-relay.py) runs on vigneshPC as user `fssd` (10.42.0.92:8095, clients
10.42.0.2 and 10.42.0.1 only; start/stop need a token, `~/ric-taap/run/relay.token`, mode 600, copied into the core
Secret `fct-dash-sim`). It reads each run directory incrementally and stamps the xApp and RIC log lines with the
simulated time when they appear (the logs have no time of their own), in `events.jsonl` of the run; a run it did not
watch shows those events without a time. `app.py` passes `/api/sim/*` through to it.

```bash
MODE=apply bash infra/dash/sim.sh          # relay, token, core Secret (no sudo)
sudo MODE=apply bash infra/dash/dash.sh    # the page (app.py, index.html) and the Secret mount
MODE=check bash infra/dash/sim.sh
```

The relay is a user process and does not survive a reboot of vigneshPC: `MODE=apply bash infra/dash/sim.sh` again.
Each run directory keeps about 20 MB (the per-packet traces the page does not read are deleted); the newest 20 runs
are kept. Without the relay, `MOCK=1 python3 app.py` replays run 20261204T044109Z from
`docs/experiments/data/nsoran-es-dashboard.json`.

## Findings
1. **The loop KPM -> xApp decision -> RC control works end to end** with a real FlexRIC and a real xApp; only the RAN
   is simulated. This is the same loop the bench xApps will use.
2. **Slower than real time.** 20 simulated seconds take more than 240 s with reports every 0.1 s, and still more
   than 300 s with 0.5 s, so the report period is not the main cost. Next: measure where ns-3 spends the time
   (UE count, logging to `ns3.log`, about 760 kB per run) before long runs. A finished 5 s run took 405 s: about
   80 s of wall time per simulated second.
3. **Two RICs.** The simulator needs FlexRIC with E2AP v1; the bench runs E2AP v3. An xApp moved from the simulator
   to the bench has to be rebuilt against the bench FlexRIC, and the KPM measurement names and RC control styles
   checked against what the OAI E2 agent offers.
4. **Same decisions, different KPIs after them.** The four 5 s runs (044109Z, 093923Z, 095117Z, 081742Z) took the
   same decisions at the same simulated times (marked 1.2 s, handover 1.6 s, switch-off 1.7 s), and their KPIs agree
   until the decision. After it they differ (finding 6). Likely cause: ns-3 runs about 80x slower than real time and
   the RC controls arrive at a simulated time that depends on wall-clock timing, so the run after the decision is not
   repeatable even with the scenario's fixed random seed. The 3.2 s of the first run came with `--simTime=20`, a
   different setting (an earlier note here said "same settings"; corrected). Compare runs over several repetitions,
   not one.
5. **The switch-off rule is a placeholder.** Despite its name, the xApp does not use PRB use or throughput: a cell is
   a candidate when it has at most one UE (`numOfConnectedUEs <= 1`, commented "Example criteria",
   `xapp_es_with_cell_util.c` line 1041). Cell 2 has one UE (UE 6), so it is always chosen. A real rule (PRB use,
   load of the target after the handover) is the first thing to change.
6. **What the switch-off saves.** Mean over 0.3-1.6 s against 1.8-4.9 s of simulated time, NR cells 2-5:

   | Run | Power | DL throughput |
   |---|---|---|
   | 093923Z | 7950 -> 6654 (-16 %) | 85.6 -> 82.8 Mbit/s (-3 %) |
   | 095117Z | 7950 -> 6388 (-20 %) | 85.6 -> 76.2 Mbit/s (-11 %) |
   | 081742Z | 7950 -> 6269 (-21 %) | 85.6 -> 75.9 Mbit/s (-11 %) |

   So switching off cell 2 saves 16-21 % of the power for 3-11 % of the DL throughput; cell 3 takes UE 6 (7 UEs).
   Power is in the units of the scenario's energy model, comparable between runs only.
7. **The xApp's timeout counts wall time.** `SHUTDOWN_TIMEOUT_SEC = 30` uses `time(NULL)`; with ns-3 about 80x
   slower than real time that is only about 0.4 s of simulated time. Use the indication count or the KPM timestamp
   instead when the logic moves to the bench.
8. **Six CONTROL ACKs for one decision.** The xApp sends the handover control to all five E2 nodes (five ACKs) and the
   switch-off to the node of cell 2 (one ACK).
9. **E2 setup has no time on the page.** The E2 setups happen before ns-3 writes its first trace, so the relay has
   no simulated time to stamp them with; the page lists them with "–".

## Next
- Run the other two Orange xApps (`xapp_kpm_rc_Enhanced`, `xapp_rf_reconfiguration`) and the load-balancing scenario.
- Port the energy-saving logic to the bench FlexRIC (Experiment 12) and compare the decisions it takes on the OAI bench.
- Log energy and throughput per run (`EnergyConsumptionPrint` output of the scenario) to measure what the switch-off saves.
- Gate the switch-off on handover completion (the UE seen under the target cell in a later KPM report), not on the
  control ACK; raised with the authors as
  [Orange-OpenSource/ns-O-RAN-flexric#56](https://github.com/Orange-OpenSource/ns-O-RAN-flexric/issues/56).
- Make the switch-off rule a policy (threshold set from outside, the A1 idea of [1], section IX-A2) instead of the
  hard-coded `numOfConnectedUEs <= 1`.
- Run the energy-saving xApp together with a mobility xApp (`xapp_kpm_rc_Enhanced`) and look for the direct and
  indirect conflicts described in [1], section VIII: both send handover controls.

## References
1. C. A. O. Rauber, M. A. Habibi, X. Costa-Pérez, M. Di Renzo, M. Debbah, H. D. Schotten, "Exploring the
   Capabilities of xApps in O-RAN: From Conceptualization to Practical Implementation", IEEE Open Journal of the
   Communications Society, vol. 7, 2026, doi:[10.1109/OJCOMS.2026.3728866](https://doi.org/10.1109/OJCOMS.2026.3728866),
   open access [hal-05746868](https://hal.science/hal-05746868v1) (CC BY 4.0). Background on xApps, the near-RT RIC,
   its APIs and E2SM, and xApp conflict mitigation; their testbed (srsRAN, O-RAN SC RIC, a read-only KPI Monitoring
   xApp) stops where this experiment starts, at control. Note: section VII says FlexRIC supports "only offline data
   processing" because it stores to SQLite; the xApp here receives KPM through callbacks and acts on it at once, the
   SQLite database is only a log.
2. OpenRAN Gym, an open toolbox for O-RAN research and the reference this experiment follows: <https://openrangym.com/>.
3. Orange, ns-O-RAN-flexric (RIC-TaaP): <https://github.com/Orange-OpenSource/ns-O-RAN-flexric>.
