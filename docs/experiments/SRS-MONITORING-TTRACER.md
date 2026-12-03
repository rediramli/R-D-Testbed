# SRS Monitoring via T Tracer (Experiment 1b)

**Date**: 2026-12-03  
**Status**: ✅ SRS extracted successfully from T tracer grid data

## Summary

We successfully extracted Sounding Reference Signal (SRS) data from the T tracer grid captures of Experiment 1b. The SRS appears in **symbol 13 of UL slot 8**, occupying **14 PRBs** with mean energy ~46 dB.

## Method

The T tracer event `GNB_PHY_PUCCH_PUSCH_IQ` provides the received UL grid. For each UL slot:
- `db` is a list of 14 lists (one per OFDM symbol)
- Each symbol list contains energy values (dB) for occupied PRBs
- Symbol 13 (last symbol) contains the SRS

### Extraction Script

`infra/exp/extract-srs.py` reads a grid capture JSON, finds UL slots, and extracts SRS from symbol 13:

```bash
python3 infra/exp/extract-srs.py docs/experiments/data/bench-grid-20261103T064844Z/ul.json --output-dir /tmp
```

## Results (2026-11-03, 106 PRB, UDP UL)

| Metric | Value |
|--------|-------|
| UL slots with SRS | 4 |
| PRBs per SRS | 14 / 106 |
| Mean energy | 46.2 dB |
| Min energy | -30.0 dB (empty) |
| Max energy | 52.7 dB |

All 4 SRS samples are from slot 8 (the UL slot in the TDD pattern). The consistent 14-PRB width and ~45-48 dB energy confirm this is the SRS transmission.

## Limitations

- No PRB index information — only energy values are available
- SRS location (which 14 PRBs) is not recorded
- No frequency-domain analysis possible without PRB indices

## Next Steps

To get full SRS analysis with PRB indices and frequency-domain plots:
1. Modify `grid-trace.py` to record PRB indices alongside energy values
2. Re-run the capture with the updated tracer
3. Generate frequency-domain SRS plots and channel estimates

## Files

- `infra/exp/extract-srs.py` — SRS extraction script
- `docs/experiments/data/bench-grid-20261103T064844Z/ul.json` — source data
- `/tmp/srs-energy.png` — SRS energy bar chart
