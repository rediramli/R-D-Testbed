#!/usr/bin/env python3
"""Extract SRS from T tracer grid data (Experiment 1b).

Reads a grid capture JSON, finds UL slots, and extracts SRS from symbol 13.
Outputs a summary and optional plot of SRS energy per PRB.

Usage:
    python3 extract-srs.py docs/experiments/data/bench-grid-20261103T064844Z/ul.json
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt


def extract_srs(json_path: str, output_dir: str = "."):
    """Extract SRS from a grid capture JSON file."""
    path = Path(json_path)
    if not path.exists():
        print(f"Error: file not found: {json_path}", file=sys.stderr)
        sys.exit(1)

    with open(path) as f:
        data = json.load(f)

    nrb = data.get("nrb", 106)
    grids = data.get("grids", [])

    # Find UL slots
    ul_slots = [g for g in grids if g.get("dir") == "ul"]
    if not ul_slots:
        print("No UL slots found in this capture")
        return

    print(f"Found {len(ul_slots)} UL slots out of {len(grids)} total slots")
    print(f"Carrier width: {nrb} PRBs")
    print()

    # Extract SRS from symbol 13 for each UL slot
    srs_samples = []
    for slot in ul_slots:
        slot_num = slot.get("slot")
        db = slot.get("db", [])
        if len(db) <= 13:
            continue
        srs_energy = db[13]  # Symbol 13 = SRS
        if not srs_energy:
            continue
        # srs_energy is a list of energy values for occupied PRBs, last element is max
        # We don't have PRB indices here, just the energy values
        srs_values = [e for e in srs_energy if isinstance(e, (int, float))]
        if not srs_values:
            continue
        occupied = len(srs_values)
        srs_array = np.array(srs_values)
        mean_energy = np.mean(srs_array[np.isfinite(srs_array)])
        max_energy = np.max(srs_array[np.isfinite(srs_array)])
        srs_samples.append({
            "slot": slot_num,
            "occupied_prbs": occupied,
            "mean_db": mean_energy,
            "max_db": max_energy,
            "energy": srs_array
        })
        print(f"Slot {slot_num}: {occupied}/{nrb} PRBs occupied, "
              f"mean={mean_energy:.1f} dB, max={max_energy:.1f} dB")

    if not srs_samples:
        print("No SRS data found in symbol 13")
        return

    # Plot SRS energy distribution
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    plot_path = output_dir / "srs-energy.png"

    plt.figure(figsize=(12, 4))
    for i, sample in enumerate(srs_samples):
        # We only have energy values, not PRB indices — plot as bar chart
        energy = sample["energy"]
        prb_indices = np.arange(len(energy))
        plt.bar(prb_indices, energy, label=f"Slot {sample['slot']} "
                 f"({sample['occupied_prbs']} PRBs, {sample['mean_db']:.0f} dB)",
                 alpha=0.7, width=0.8)

    plt.xlabel("PRB index (relative)")
    plt.ylabel("Energy (dB)")
    plt.title(f"SRS Energy per PRB (Symbol 13, {len(srs_samples)} samples)")
    plt.legend(loc="upper right", fontsize=8)
    plt.grid(True, alpha=0.3)
    plt.ylim(-80, 60)
    plt.tight_layout()
    plt.savefig(plot_path, dpi=150)
    print(f"\nSaved plot: {plot_path}")

    # Summary statistics
    all_energies = np.concatenate([s["energy"][np.isfinite(s["energy"])]
                                   for s in srs_samples])
    print(f"\n=== SRS Summary ===")
    print(f"Total samples: {len(srs_samples)} slots")
    print(f"Occupied PRBs per sample: {srs_samples[0]['occupied_prbs']}/{nrb}")
    print(f"Mean energy across all PRBs: {np.mean(all_energies):.1f} dB")
    print(f"Min energy: {np.min(all_energies):.1f} dB")
    print(f"Max energy: {np.max(all_energies):.1f} dB")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Extract SRS from T tracer grid data")
    parser.add_argument("json_file", help="Path to grid capture JSON file")
    parser.add_argument("--output-dir", default=".", help="Output directory for plots")
    args = parser.parse_args()
    extract_srs(args.json_file, args.output_dir)
