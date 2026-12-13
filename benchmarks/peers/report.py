#!/usr/bin/env python3
"""Audit the archived runs, then regenerate compact per-workload and aggregate reports."""

import argparse
import csv
import gzip
import math
import statistics as stats
from collections import defaultdict
from pathlib import Path

from measure import COLUMNS, LIVE_COLUMNS, verify, verify_live
from summarize import aggregate, percentile, read

OPS = ("first", "update", "redraw", "pan", "select")
NAMES = {"first": "First render", "update": "Update", "redraw": "Redraw", "pan": "Pan", "select": "Selection"}
PEERS = {"DG": "DGCharts", "PN": "PNChart", "SU": "ChartView", "best": "Fastest peer"}
LATENCY = ("total_ms_p50", "total_ms_p95", "work_ms_p50", "cpu_ms_p50")


def load_run(path, live=False):
    """Check each original run independently before combining rotations."""
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt") as source:
        reader = csv.reader(source)
        if next(reader) != (LIVE_COLUMNS if live else COLUMNS):
            raise ValueError(f"Unexpected header in {path}")
        rows = list(reader)
    by_case = defaultdict(list)
    for row in rows:
        by_case[":".join(row[:3])].append(row)
    if not by_case:
        raise ValueError(f"Empty run in {path}")
    first = next(iter(by_case.values()))
    samples = len(first) if live else sum(r[3] == "first" for r in first)
    if samples < 2:
        raise ValueError(f"Need at least two observations per phase in {path}")
    for case, records in by_case.items():
        (verify_live if live else verify)(records, [case], samples)
    return by_case


def audit(paths, live=False):
    """Refuse incomplete rotations and report per-case sample counts."""
    runs = [load_run(path, live) for path in paths]
    if any(run.keys() != runs[0].keys() for run in runs[1:]):
        raise ValueError("The series of rotations covers different cases")
    print(f"{paths[0].stem}: {len(runs)} runs, {len(runs[0])} configurations, "
          f"{sum(len(v) for run in runs for v in run.values()):,} observations")
    return runs


def write_csv(path, rows):
    """Keep one sortable row per measurement or comparison."""
    with path.open("w") as target:
        writer = csv.DictWriter(target, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def match(rows):
    """Choose the fastest supported competitor independently for each metric and workload."""
    cells = defaultdict(dict)
    for row in rows:
        cells[row["kind"], row["count"], row["operation"]][row["library"]] = row
    for (kind, size, phase), cell in cells.items():
        home = cell.get("JH")
        if home is None or len(cell) < 2:
            raise ValueError(f"Unpaired case {kind} {size} {phase}")
        for peer in [k for k in cell if k != "JH"] + ["best"]:
            result = dict(kind=kind, count=size, operation=phase, peer=peer)
            for col in LATENCY:
                other = min((r for k, r in cell.items() if k != "JH"), key=lambda r: r[col]) if peer == "best" else cell[peer]
                result["jh_" + col] = home[col]
                result["peer_" + col] = other[col]
                result["source_" + col] = other["library"]
                result["speedup_" + col] = other[col] / home[col]
            yield result


def speed(ratios):
    """Give each workload one vote and one weight regardless of its number of samples."""
    return f"{sum(x > 1 for x in ratios)}/{len(ratios)} · {stats.geometric_mean(ratios):.2f}×"


def attach_rotations(best, paths):
    """Count wins in each launch rotation without weighting long-running cases more heavily."""
    ratios = defaultdict(list)
    for path in paths:
        for row in match(aggregate(read([path]))):
            if row["peer"] == "best":
                key = row["kind"], row["count"], row["operation"]
                ratios[key].append(row["speedup_total_ms_p50"])
    for row in best:
        values = ratios[row["kind"], row["count"], row["operation"]]
        row.update(rounds=len(values), rounds_won=sum(x > 1 for x in values),
                   minimum_ratio=min(values), maximum_ratio=max(values))


def build_latency(paths, out, name):
    """Report direct wins and ratios for wall time, pre-composition work and process CPU."""
    audit(paths)
    rows = list(aggregate(read(paths)))
    write_csv(out / (name + ".csv"), rows)
    comparisons = list(match(rows))
    lines = [
        "| Peer | Phase | Total P50 | Total P95 | Before composition P50 | CPU P50 |",
        "| --- | --- | ---: | ---: | ---: | ---: |",
    ]
    for code, label in PEERS.items():
        for phase in OPS:
            batch = [r for r in comparisons if r["operation"] == phase and r["peer"] == code]
            if batch:
                metrics = [speed([r["speedup_" + col] for r in batch]) for col in LATENCY]
                lines.append("| " + " | ".join([label, NAMES[phase]] + metrics) + " |")
    best = [r for r in comparisons if r["peer"] == "best"]
    attach_rotations(best, paths)
    write_csv(out / (name + "-comparisons.csv"), best)
    decisive = sum(1 / r["speedup_total_ms_p50"] < 0.95 for r in best)
    consistent = sum(r["rounds_won"] == len(paths) for r in best)
    lines.extend(["", f"JHChart took over 5% less time in {decisive}/{len(best)} median comparisons. "
                  f"The [per-case comparison]({name}-comparisons.csv) lists the fastest peer for each metric "
                  "and the range of median speed ratios across rounds."])
    if len(paths) > 1:
        lines.append(f"It had a lower median total in every round for {consistent}/{len(best)} cases.")
    lines.extend(["", "### Results within 5% or slower", "",
                  "Every row where JHChart took at least 95% of the fastest peer’s median total time appears below.", "",
                  "| Workload | Phase | JHChart (ms) | Peer | Peer (ms) | JHChart time relative to peer |",
                  "| --- | --- | ---: | --- | ---: | ---: |"])
    for row in best:
        ratio = 1 / row["speedup_total_ms_p50"]
        if ratio >= 0.95:
            lines.append(f"| {row['kind']} {row['count']} | {NAMES[row['operation']]} | {row['jh_total_ms_p50']:.3f} "
                         f"| {PEERS[row['source_total_ms_p50']]} | {row['peer_total_ms_p50']:.3f} | {ratio:.1%} |")
    if all(1 / r["speedup_total_ms_p50"] < 0.95 for r in best):
        lines.append("| None |  |  |  |  |  |")
    return lines, rows, best


def live_results(paths, out):
    """Pair main-thread work with the next display-link interval, never with an inferred device frame rate."""
    records = defaultdict(list)
    for run in audit(paths, live=True):
        for key, values in run.items():
            records[key].extend(values)
    summary = []
    for key, frames in sorted(records.items()):
        lib, kind, size = key.split(":")
        nums = [list(map(float, r[4:])) for r in frames]
        intervals = [x[0] for x in nums]
        row = dict(kind=kind, count=int(size), library=lib, callbacks=len(frames),
                   callbacks_per_second=round(1000 / stats.mean(intervals), 2),
                   intervals_over_25ms=sum(x > 25 for x in intervals))
        for i, name in enumerate(("interval_ms", "submit_ms", "cpu_ms")):
            values = [x[i] for x in nums]
            row[name + "_p50"] = round(stats.median(values), 5)
            row[name + "_p95"] = percentile(values, 95)
        summary.append(row)
    write_csv(out / "live.csv", summary)
    cases = defaultdict(dict)
    for row in summary:
        cases[row["kind"], row["count"]][row["library"]] = row
    lines = ["| Workload | JHChart callbacks/s | Best peer callbacks/s | JHChart P50/P95 (ms) | Fastest peer P50/P95 (ms) |",
             "| --- | ---: | ---: | ---: | ---: |"]
    for (kind, n), case in sorted(cases.items()):
        home = case["JH"]
        peers = [v for k, v in case.items() if k != "JH"]
        fastest = min(peers, key=lambda r: r["submit_ms_p50"])
        most = max(peers, key=lambda r: r["callbacks_per_second"])
        lines.append(f"| {kind} {n} | {home['callbacks_per_second']:.1f} | {PEERS[most['library']]} "
                     f"{most['callbacks_per_second']:.1f} | {home['submit_ms_p50']:.2f} / {home['submit_ms_p95']:.2f} "
                     f"| {PEERS[fastest['library']]} {fastest['submit_ms_p50']:.2f} / {fastest['submit_ms_p95']:.2f} |")
    wins = sum(case["JH"]["submit_ms_p50"] < min(r["submit_ms_p50"] for lib, r in case.items() if lib != "JH")
               for case in cases.values())
    lines.extend(["", f"JHChart had the lowest median submission time in {wins}/{len(cases)} cases. "
                  "The requested display-link rate was 60 callbacks/s. The callback rate and "
                  "the time spent submitting a chart measure different parts of the update."])
    return lines


def before_after(path, rows, out):
    """Match identical JHChart input sets only and keep pre-existing feature differences visible."""
    audit([path])
    initial = {(r["kind"], r["count"], r["operation"]): r for r in aggregate(read([path])) if r["library"] == "JH"}
    pairs = []
    for row in rows:
        key = row["kind"], row["count"], row["operation"]
        if row["library"] != "JH" or key not in initial:
            continue
        old = initial[key]
        pairs.append(dict(kind=key[0], count=key[1], operation=key[2],
                          old_ms=old["total_ms_p50"], new_ms=row["total_ms_p50"],
                          old_cpu_ms=old["cpu_ms_p50"], new_cpu_ms=row["cpu_ms_p50"],
                          old_max_layers=old["max_layers"], new_max_layers=row["max_layers"]))
    write_csv(out / "before-after.csv", pairs)
    lines = ["| Phase | Total P50 | CPU P50 |", "| --- | ---: | ---: |"]
    for phase in OPS:
        group = [p for p in pairs if p["operation"] == phase]
        if group:
            wall = speed([p["old_ms"] / p["new_ms"] for p in group])
            cpu = speed([p["old_cpu_ms"] / p["new_cpu_ms"] for p in group])
            lines.append(f"| {NAMES[phase]} | {wall} | {cpu} |")
    return lines


def memory(rows):
    """Compare process high-water marks and layer counts once per engine and input size."""
    cases = defaultdict(dict)
    for row in rows:
        case = cases[row["kind"], row["count"]]
        peak, layers = case.get(row["library"], (0, 0))
        case[row["library"]] = max(peak, row["process_peak_mib"]), max(layers, row["max_layers"])
    lines = ["| Matched peer | Cases | JHChart peak (MiB) | Peer peak (MiB) | JHChart layers | Peer layers |",
             "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for code in ("DG", "PN", "SU"):
        common = [case for case in cases.values() if code in case]
        if common:
            data = [stats.median(case[lib][i] for case in common) for i in range(2) for lib in ("JH", code)]
            lines.append(f"| {PEERS[code]} | {len(common)} | " + " | ".join(f"{v:.1f}" for v in data) + " |")
    return lines


def follow_up(primary, repeated):
    """Show every original P95 loss, including cases that remain slower after the larger sample."""
    rows = {(r["kind"], r["count"], r["operation"]): r for r in repeated}
    lines = ["| Case | Phase | Original JH / peer (ms) | New JH / peer (ms) | Fastest peer in new runs |",
             "| --- | --- | ---: | ---: | --- |"]
    for original in primary:
        if original["speedup_total_ms_p95"] >= 1:
            continue
        key = original["kind"], original["count"], original["operation"]
        new = rows.get(key)
        label = f"| {key[0]} {key[1]} | {NAMES[key[2]]} | "
        before = f"{original['jh_total_ms_p95']:.3f} / {original['peer_total_ms_p95']:.3f} | "
        after = (f"{new['jh_total_ms_p95']:.3f} / {new['peer_total_ms_p95']:.3f} | "
                 f"{PEERS[new['source_total_ms_p95']]} |") if new else "— | — |"
        lines.append(label + before + after)
    return lines


def main():
    """Generate the Markdown and CSV reports using only validated archives and the standard library."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=Path, nargs="+", required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--live", type=Path, nargs="+")
    parser.add_argument("--export", type=Path, nargs="+")
    parser.add_argument("--extra", type=Path, nargs="+")
    parser.add_argument("--swiftui", type=Path, nargs="+")
    parser.add_argument("--tail", type=Path, nargs="+", help="Independent follow-up for high P95 workloads")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    table, rows, best = build_latency(args.runs, args.out, "native")
    lines = [
        "# Peer benchmark results", "",
        "The [method and limitations](../README.md) apply to every table. "
        "The results describe the simulator and revisions listed there.", "",
        "Each cell gives the number of strictly faster JHChart results over the number of comparable cases, "
        "followed by the geometric mean of peer time divided by JHChart time. Higher ratios favor JHChart. "
        "Each chart and input size carries equal weight within a phase. The fastest peer may differ by metric. "
        "Small differences are sensitive to system load.", "",
        "## Native-scale rendering", "",
        f"The [full table](native.csv) contains {len(rows)} library results across {len(best)} comparable workloads. "
        "Total time includes submission, forced display and image composition. CPU covers all threads in the process.", "",
        *table, "",
        "## Process memory and layer counts", "",
        "The table gives medians over matched chart and size pairs. Each pair contributes the maximum recorded "
        "process high-water mark and layer count over all phases and rounds. The host and common fixtures contribute "
        "to process memory. Layer counts exclude masks and the off-process render server.", "",
        *memory(rows),
    ]
    if args.baseline:
        lines.extend(["", "## Changes since 3aeff51", "",
                      "The [matched pairs](before-after.csv) exclude progress rings. The old revision could not hide "
                      "all axes and labels or set an explicit stroke budget. These ratios include the effect of those options.", "",
                      *before_after(args.baseline, rows, args.out)])
    if args.live:
        lines.extend(["", "## Sustained updates", "",
                      "Submission time includes synchronous layout and transaction flush. The peer with the shortest "
                      "median submission supplies both submission percentiles. Callback rate includes time between ticks, "
                      "including deferred work and simulator scheduling. See [all callback statistics](live.csv).", "",
                      *live_results(args.live, args.out)])
    for paths, name, title in [(args.export, "export", "2× bitmap export"), (args.extra, "extra", "Extended features"),
                               (args.swiftui, "swiftui", "SwiftUI hosts")]:
        if paths:
            lines.extend(["", "## " + title, "", f"[All timings]({name}.csv)", "",
                          *build_latency(paths, args.out, name)[0]])
    if args.tail:
        lines.extend(["", "## Tail latency follow-up", "",
                      f"The native runs had {sum(r['speedup_total_ms_p95'] < 1 for r in best)} cases where "
                      "JHChart's P95 exceeded the fastest peer's. "
                      "The follow-up used 33 samples per phase in three independent rotations of the affected chart "
                      "types and sizes from the published study. Reruns can have different slow cases. "
                      "The size filter also includes OHLC at 80 samples. These observations are separate from the original "
                      "136 comparisons. See [all follow-up timings](tail.csv) and the matched P95 values below.", "",
                      *follow_up(best, build_latency(args.tail, args.out, "tail")[2])])
    (args.out / "REPORT.md").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
