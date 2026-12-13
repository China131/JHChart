#!/usr/bin/env python3
"""Summarize raw samples without pooling across sizes, operations or engines."""

import argparse
import csv
import gzip
import math
import statistics
from collections import defaultdict
from pathlib import Path


def percentile(values, p):
    """Nearest-rank percentile, retaining slow observations including the worst in short pilot runs."""
    return sorted(values)[math.ceil(len(values)*p/100)-1]


def read(files):
    """Keep each engine's per-case observations intact across repeated blocks."""
    groups = defaultdict(list)
    for path in files:
        opener = gzip.open if path.suffix == ".gz" else open
        with opener(path, "rt") as raw:
            for row in csv.DictReader(raw):
                row["work_ms"] = float(row["commit_ms"]) + float(row["display_ms"])
                key = (row["kind"], int(row["count"]), row["operation"], row["library"])
                groups[key].append(row)
    return groups


def aggregate(groups):
    """Report latencies and CPU independently. A process peak is only exclusive under --isolate."""
    for (kind, size, operation, lib), rows in sorted(groups.items()):
        report = dict(kind=kind, count=size, operation=operation, library=lib, samples=len(rows))
        for column in ("work_ms","composite_ms","total_ms","cpu_ms"):
            values = [float(r[column]) for r in rows]
            report[column+"_p50"] = round(statistics.median(values),5)
            report[column+"_p95"] = percentile(values,95)
        report["max_layers"] = max(int(r["layers"]) for r in rows)
        report["process_peak_mib"] = round(max(int(r["peak_bytes"]) for r in rows)/1048576,2)
        yield report


def compare(rows, metric, percentile_name):
    """Print the fastest peer in every comparable workload and retain all losses."""
    cases = defaultdict(dict)
    for r in rows:
        key = (r["kind"],r["count"],r["operation"])
        cases[key][r["library"]] = r[metric+"_ms_"+percentile_name]
    wins = defaultdict(list)
    for (kind,n,phase), values in cases.items():
        here = values.get("JH")
        if not here or len(values)<2:
            continue
        best, peer = min((v,k) for k,v in values.items() if k != "JH")
        wins[phase].append(here < best)
        if here >= best:
            print(f"{kind:<12} {n:>7} {phase:<6} {here:>8.3f} vs {peer} {best:>8.3f} ({here/best:.2f}x)")
    for phase, results in wins.items():
        print(f"{phase:<6} {sum(results)}/{len(results)} faster than the fastest peer")


def main():
    """Write a compact per-library CSV and print any cases that need attention."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", nargs="+",type=Path)
    parser.add_argument("--save",type=Path)
    parser.add_argument("--percentile",choices=["p50","p95"],default="p50")
    parser.add_argument("--metric",choices=["work","total","cpu","composite"],default="total")
    args = parser.parse_args()
    rows = list(aggregate(read(args.inputs)))
    if args.save:
        with args.save.open("w") as file:
            writer = csv.DictWriter(file, fieldnames=list(rows[0]), lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)
    compare(rows,args.metric,args.percentile)


if __name__ == "__main__":
    main()
