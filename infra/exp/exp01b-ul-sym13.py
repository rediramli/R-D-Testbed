#!/usr/bin/env python3
"""What occupies the last UL symbol (13)? Experiment 1b, from grid-trace.py JSON captures (no bench access).

The grid in the JSON is db[PRB][symbol] (nrb x 14, dB). For every traced UL grid this prints the PRBs of symbol 13
whose energy is within --margin dB of the strongest PRB/symbol of that slot, and names them against the OAI
2026.w40 PUCCH layout (openair2/LAYER2/NR_MAC_gNB/nr_radio_config.c, one antenna port, MAX_MOBILES_PER_GNB 16):
  PUCCH format 2 (CSI report): PRB 8*k to 8*k+7, symbol 13   (8 PRB per resource, one resource here: PRB 0-7)
  PUCCH format 0 (HARQ-ACK, SR): PRB 8 + UE index, symbol 13  (1 PRB)
SRS is not configured on the bench (do_SRS is not set in gnb.yaml; the default is "none").

  python3 infra/exp/exp01b-ul-sym13.py docs/experiments/data/bench-grid-20261103T064844Z/*.json
"""
import argparse
import json
import sys

PUCCH2_PRB = 8      # get_pucch2_size(): 8 PRB for up to 4 antenna ports
N_PUCCH2 = 1        # get_nb_pucch2_per_slot() with 16 UEs, TDD 7/1/2 at 5 ms


def ranges(v):
    """sorted ints -> 'a-b,c' text"""
    out, start, prev = [], None, None
    for x in v + [None]:
        if start is not None and x == prev + 1:
            prev = x
            continue
        if start is not None:
            out.append(f"{start}-{prev}" if prev > start else f"{start}")
        start = prev = x
    return ",".join(out)


def name(prbs):
    if not prbs:
        return "empty"
    f2 = range(0, PUCCH2_PRB * N_PUCCH2)
    if set(prbs) <= set(f2) and len(prbs) == PUCCH2_PRB:
        return "PUCCH format 2 (CSI)"
    if len(prbs) == 1 and prbs[0] >= len(f2):
        return f"PUCCH format 0 (HARQ-ACK/SR, UE index {prbs[0] - len(f2)})"
    return "other"


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("files", nargs="+")
    ap.add_argument("--margin", type=float, default=20.0, help="dB below the slot's strongest PRB/symbol (default 20)")
    a = ap.parse_args()
    for f in a.files:
        with open(f) as fh:
            d = json.load(fh)
        labels = {(r["frame"], r["slot"]): [l.get("ch") for l in r.get("labels", [])] for r in d.get("rows", [])}
        for g in d.get("grids", []):
            if g["dir"] != "ul":
                continue
            db = g["db"]
            top = max(max(p) for p in db)
            s13 = [p for p in range(len(db)) if db[p][13] >= top - a.margin]
            rest = [p for p in range(len(db)) if max(db[p][:13]) >= top - a.margin]
            print(f"{f}  {g['frame']}.{g['slot']}  max {top:.0f} dB  symbol 13: PRB {ranges(s13) or '-'}"
                  f" ({name(s13)})  symbols 0-12: {len(rest)} PRB  labels {labels.get((g['frame'], g['slot']), [])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
