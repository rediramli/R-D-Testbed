# Experiment 1b: The resource grid, live (which PRBs and symbols are occupied)

Status: **G1 done** 2026-11-03 on the bench (branch `exp/01b-resource-grid`): the gNB's own T tracer shows the
resource grid per slot. **G2 and G3 built** (grid relay, dashboard API and page, tested in mock mode); bench check pending.
**G4 done** (training module [Module 1b](../training/MOD-01b-resource-grid.md) with exercises). RF simulator mode only;
nothing is transmitted. Requested by Prof. Pei: see a UE attach and which PRBs it occupies, including during random access.
Background: [Module 1](../training/MOD-01-bandwidth.md), Section 3.2 (the resource grid).

## Summary (G1)
| Question | Answer |
|---|---|
| Can the bench show which PRBs and symbols are occupied, per slot? | Yes, from the signal itself: the gNB's transmitted DL grid (`txdataF`) and received UL grid (`rxdataF`) through the OAI T tracer, with the scheduler's labels (RNTI, PRB range, symbols, MCS) |
| Does the grid match theory? | SSB/PBCH at PRB 43-62, symbols 8-11, exactly as predicted from the SSB and point A ARFCNs; PDSCH fills PRB 0-105 under UDP DL; every PUSCH label matches the received energy (4 of 4) |
| Is random access visible? | Yes, Msg1 to Msg4 in order, twice: PRACH preamble, RAR 5.5 ms later, Msg3 PUSCH on PRB 0-7 (MCS 1) with the TC-RNTI, Msg4 to the same RNTI (225 bytes) |
| What does it cost? | 2 GiB of RAM while the tracer is on (T cache); captures are short (20-80 slots) and read in about 0.03 s |
| Limits found | UL grid only for slots with slot % 4 = 0 (an OAI event limitation); no PRACH signal event; PUCCH labels rare in rfsim; captures refused above 106 PRB |

## Method
`grid-trace.py` connects to the T tracer of the gNB (port 2021, gNB option `--T_stdout 2 --T_nowait`; the normal log
output stays). It reads the event formats from the `T_messages.txt` the gNB sends on connect, turns on a few events for
a short capture, and turns them off again. Per slot it computes the mean energy of the 12 subcarriers of each PRB in
each of the 14 symbols (dB) and marks a PRB/symbol as occupied when it is within 60 dB of the strongest one.

| Event | Gives |
|---|---|
| `GNB_PHY_DL_OUTPUT_SIGNAL` | transmitted DL grid of a slot, 14 x 1536 I/Q at 106 PRB (86 KB) |
| `GNB_PHY_PUCCH_PUSCH_IQ` | received UL grid; only in slots where the gNB expects PUCCH or PUSCH |
| `GNB_PHY_UL_FD_PUSCH_IQ` | PUSCH label: RNTI, `rb_start`, `rb_size`, symbols, MCS |
| `GNB_MAC_DL`, `GNB_MAC_UL`, `GNB_MAC_DL_PDU_WITH_DATA` | PDSCH and PUSCH scheduling per RNTI (MCS, TBS, bytes) |
| `ENB_PHY_INITIATE_RA_PROCEDURE`, `GNB_MAC_DL_RAR_PDU_WITH_DATA` | Msg1 (preamble detected) and Msg2 (RAR) |
| `GNB_PHY_MIB` | SSB/PBCH slot |

No MAC payload is kept or printed (it can hold NAS identities); only sizes and scheduling values.

`infra/exp/exp01b-grid.sh` runs the stage on REDLAB, one mode at a time:
`MODE=on` (firewall, boot unit, gNB with T, UE restart), `MODE=check` (idle cell, UDP DL, UDP UL), `MODE=ra` (UE restart
with the capture armed), `MODE=off` (gNB without T, firewall and boot unit removed).

## Results (2026-11-03, 106 PRB, TDD 7 DL / 1 mixed (6 DL + 4 UL symbols) / 2 UL slots, noise off)
Data: [bench-grid-20261103T064844Z](data/bench-grid-20261103T064844Z) (one `MODE=check` run on its own: idle, UDP DL,
UDP UL), [bench-grid-ra-20261103T063206Z](data/bench-grid-ra-20261103T063206Z) (random access).

| Case | What the grid shows |
|---|---|
| Idle cell | SSB in slot 0 every 20 ms on PRB 43-62, symbols 8-11 (table below); CSI-RS across PRB 0-105 on symbol 13, 11 dB weaker. Slot 1: PDCCH (symbol 0) and SIB1 PDSCH (symbols 2-11) on PRB 29-68. Most DL slots empty |
| UDP DL | PDSCH on PRB 0-105, symbols 0-13 in DL slots, symbols 0-5 in the mixed slot; MCS 26-28, TBS 9737-10497 bytes per slot |
| UDP UL | PUSCH on PRB 0-105, symbols 0-12 in UL slot 8, matching the label `rb=[0,105] sym=[0,12]`; symbol 13 left for PUCCH/SRS |
| UL slot without PUSCH | symbol 13 only: PUCCH format 2 (CSI report) on PRB 0-7 every 8th frame, PUCCH format 0 (HARQ-ACK/SR) on PRB 8 + UE index; no SRS (Finding 9) |

The SSB as the grid shows it (slot 144.0, idle), the textbook structure of TS 38.211 Section 7.4.3.1:

| Symbol | PRB | Content |
|---|---|---|
| 8 | 47-58 (12 PRB) | PSS (127 subcarriers) |
| 9 | 43-62 (20 PRB) | PBCH |
| 10 | 43-62 | SSS on the middle 12 PRB, PBCH on the edges (edges 6 dB weaker) |
| 11 | 43-62 (20 PRB) | PBCH |
| 13 | 0-105 | CSI-RS (`do_CSIRS: 1` on the bench), not part of the SSB |

Random access (UE restart; two runs, the same pattern):

| Step | Run 1 | Run 2 | Channel |
|---|---|---|---|
| Msg1 | 847.19, preamble 30 | 541.19, preamble 1 | PRACH (UL) |
| Msg2 | 848.10 (+5.5 ms) | 542.10 (+5.5 ms) | PDSCH with the RAR, RA-RNTI |
| Msg3 | 848.19, PRB 0-7, MCS 1 | 542.19, PRB 0-7, MCS 1 | PUSCH with the TC-RNTI (b7f4, dc7a) |
| Msg4 | 849.10, 225 bytes | 543.10, 225 bytes | PDSCH to the same RNTI (contention resolution) |

For the class: random access does **not** use PUCCH. Msg1 is PRACH, Msg3 is PUSCH; PUCCH first carries the HARQ-ACK for
Msg4, and later SR and CSI once the UE is connected.

## Findings
1. **OAI 2026.w40 grid layout.** Both `txdataF` and the fft-shifted `rxdataF` hold the carrier contiguously from index 0:
   PRB p is subcarriers 12p to 12p+11 (`nr_dlsch.c` `get_block_start_sc`, `slot_fep_nr.c` `fftshift_inplace`). A first
   version assumed the DC-centred layout (offset 900 at 1536) and put the 22-PRB guard band in the middle of the carrier.
2. **UL grid event limitation.** `rxdataF` is a ring of 4 slots (`RU_RX_SLOT_DEPTH`), but `GNB_PHY_PUCCH_PUSCH_IQ` always
   sends ring entry 0. The traced UL grid belongs to the slot only when slot % 4 = 0, which is slot 8 of each frame in
   this TDD pattern. Labels are kept for every slot.
3. **Msg1 without a signal.** `GNB_PHY_PRACH_INPUT_SIGNAL` is defined but never sent; the preamble detection event
   (`ENB_PHY_INITIATE_RA_PROCEDURE`) gives the slot and preamble. Its PRBs follow from `msg1-FrequencyStart` and FDM.
4. **PUCCH labels are rare in rfsim:** `GNB_MAC_PUCCH_POWER_CONTROL` is sent only with a measured PUCCH SNR (1-2 labels
   per random access here).
5. **T buffer limit.** One event must fit 256 KiB or the gNB aborts. A DL slot at 273 PRB is 344 KB, so captures are
   refused above 106 PRB.
6. **Security.** The tracer always binds 0.0.0.0 and the gNB uses the host network. On 2026-10-28 REDLAB rebooted with
   the T options in the Deployment and without the iptables rules: port 2021 was open on the bench LAN, campus WiFi and
   Tailscale until 2026-11-03 (found and closed then; no client was connected at that moment). Since then `MODE=on`
   installs a boot unit that restores the rules before k3s, and every mode fails if T is on without the rules.
7. **Check per symbol.** The first SSB check took the PRBs occupied in any symbol of the SSB slot; CSI-RS on symbol 13
   (or PDSCH in the same slot) made that the whole carrier. The check now looks for a symbol whose occupied PRBs are
   exactly the predicted block (symbols 9-11 here).
8. **One client only.** The tracer accepts one client at a time; three modes run in parallel failed with
   `Connection refused` and restarted the UE under each other. Run one mode at a time.
9. **UL symbol 13 is PUCCH, not SRS** (checked 2026-12-03 from the 2026-11-03 captures with
   `infra/exp/exp01b-ul-sym13.py`). The first reading ("symbol 13 across the carrier") counted every PRB within 60 dB
   of the strongest one, which includes the 2-9 dB leakage. Within 20 dB, symbol 13 holds about 54 dB on PRB 0-7 only
   (44 slots, all in frames with frame % 8 = 0, i.e. every 80 ms) or on one PRB, 8 or 9 (301 slots). That is the OAI
   2026.w40 PUCCH layout (`nr_radio_config.c`, one antenna port, 16 UEs maximum): format 2 for CSI reports on PRB 0-7,
   symbol 13; format 0 for HARQ-ACK and SR on PRB 8 + UE index, symbol 13 (PRB 9 in the run where the UE had index 1).
   SRS is not configured: `do_SRS` is not set in `gnb.yaml` and its default is `none` (`gnb_paramdef.h`). The grid in
   the JSON is `db[PRB][symbol]` (nrb x 14). 4 slots show symbol 13 energy across PRB 0-105 (not explained yet).

## G2: grid relay and dashboard API
`grid-relay.py` runs on REDLAB (Deployment `grid-relay` in `fct-dash`, host network, `infra/dash/grid-ran.yaml`). It is
the only client of the tracer, binds 10.42.0.1:8094 only, runs one capture at a time with `grid-trace.py`'s code and
needs a token (Secret `grid-relay-token`, copied to the core as `fct-dash-grid`) to start one. It reads the tracer state
from `/proc/net/tcp`, so a status request does not take the single tracer connection. Results carry whole-dB energies
and scheduling labels only.

| Dashboard API | Does |
|---|---|
| `GET /api/grid/status` | relay and tracer state, carrier width, running job, last capture |
| `POST /api/grid` `{"action": "snapshot", "slots": 20-80}` | one capture (admin key) |
| `POST /api/grid` `{"action": "ra"}` | arms a random-access capture, then starts the UE (admin key; the UE must be stopped) |
| `GET /api/grid/result` | the last capture |

The dashboard refuses a capture when the carrier width is unknown (profile relay not available): above 106 PRB a DL slot
does not fit the T buffer and the gNB would abort. In mock mode the API answers with the bench captures above.

## G3: dashboard page (Experiments, 1b)
- Grid over time: PRB (vertical) x symbol (horizontal), 14 symbols per slot, on a continuous slot axis. DL energy in
  blue, UL energy in orange (the pair passes the colour-vision checks for all pairs); darker is stronger. Slots without a
  traced grid (UL slots with slot mod 4 not 0) are grey. Outlines: PUSCH as scheduled (label), SSB block (dashed).
  The header names the most telling channel per slot (Msg1/Msg2/SSB/PUSCH/PDSCH). Hover gives slot, symbol, PRB, dB and
  labels; click a slot for the detail.
- Slot detail: one slot at a larger scale, with its channel list. Slot 0 under DL load shows the textbook picture: PDCCH
  in symbol 0, PDSCH on PRB 0-42 only (scheduled below the SSB), PSS on PRB 47-58 in symbol 8, PBCH/SSS on PRB 43-62 in
  symbols 9-11.
- Random access: Msg1 to Msg4 with slot and time from the PRACH (+5.5, +10, +15.5 ms on the bench).
- Table view of all slots and labels.
- Controls (admin key): UDP DL/UL and Stop (to fill the grid), Snapshot (20/40/80 slots), Live (a new 20-slot snapshot
  about every 5 s, so UE on/off or a speed test shows up by itself), UE Stop, Capture attach. The grid changes only with a
  new capture; the toolbar UE Start does not record the attach (use Capture attach).

Install on the bench (once): `sudo MODE=apply bash infra/dash/dash.sh` (page, API, Secret mount), then
`MODE=apply bash infra/dash/grid.sh` (relay). Live captures need the tracer: `sudo MODE=on bash infra/exp/exp01b-grid.sh`;
`sudo MODE=off ...` when done. Without the tracer the page says so and shows nothing new.

## Open
- G4 (training module [Module 1b](../training/MOD-01b-resource-grid.md) with exercises) is written; review and teaching
  feedback pending.
- SRS on the grid: needs `do_SRS: periodic` in `gnb.yaml` (a gNB restart); then symbol 13 should also show SRS.
- One capture (run 063157Z) had a `GNB_PHY_MIB` label in slot 656.0 whose grid held only CSI-RS; the SSB was in 658.0.
  Find out whether the MIB event and the DL grid can refer to different slots.
