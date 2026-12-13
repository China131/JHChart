#!/usr/bin/env python3
"""Run optimized simulator builds with reproducible case ordering, raw timings and pixel checks."""

import argparse
import csv
import math
import os
import time
import subprocess
from pathlib import Path

DEVICE = os.getenv("PEER_DEVICE", "booted")
APP = "org.jhchart.PeerBench"
ALL = ("JH", "DG", "PN", "SU")
MATRIX = {
    "line": ((64, 1000, 10000), ALL),
    "noisy": ((1000, 10000), ALL),
    "curve": ((128, 1000), ALL),
    "points": ((32, 256), ALL),
    "axes": ((10,), ALL),
    "multi": ((96, 1000), ALL),
    "area": ((96, 1000), ("JH","DG","SU")),
    "sampled": ((10000, 100000), ("JH","SU")),
    "bar": ((16, 128, 512), ALL),
    "stack": ((24, 128), ("JH","DG")),
    "hbar": ((24, 128), ("JH","DG")),
    "mixed": ((16, 128), ("JH","DG","SU")),
    "pie": ((8, 48), ALL),
    "donut": ((8, 48), ("JH","DG","PN")),
    "radar": ((8, 32), ("JH","DG","PN")),
    "scatter": ((128, 1000, 4000), ("JH","DG","PN")),
    "bubble": ((96, 1000), ("JH","DG")),
    "candle": ((80, 500), ("JH","DG")),
    "ohlc": ((80, 500), ("JH","DG")),
    "interactive": ((10000, 100000), ("JH","DG")),
    "rings": ((4, 8), ("JH", "SU")),
}
SWIFTUI = {
    "line": ((64, 1000), ("JH", "SU")),
    "noisy": ((1000,), ("JH", "SU")),
    "curve": ((128,), ("JH", "SU")),
    "area": ((1000,), ("JH", "SU")),
    "bar": ((16, 128), ("JH", "SU")),
    "pie": ((8, 48), ("JH", "SU")),
    "rings": ((4, 8), ("JH", "SU")),
}
EXTENDED = {
    "step": ((128, 1000), ("JH", "DG")),
    "dash": ((128, 1000), ("JH", "DG")),
    "symbols": ((128, 1000), ("JH", "DG")),
    "signed": ((24, 128), ("JH", "DG")),
    "barValues": ((12, 36), ("JH", "DG", "PN")),
    "pieValues": ((6, 8), ("JH", "DG", "PN")),
    "allmarks": ((16, 80), ("JH", "DG")),
}
COLUMNS = "library,kind,count,operation,iteration,commit_ms,display_ms,composite_ms,total_ms,cpu_ms,layers,peak_bytes,ink,chroma,hash".split(",")

LIVE_COLUMNS = "library,kind,count,iteration,interval_ms,submit_ms,cpu_ms,target_ms".split(",")
LIVE_SIZES = {
    "line": (64,1000), "noisy": (1000,), "curve": (128,), "points": (256,), "axes": (10,),
    "area": (1000,), "sampled": (100000,), "bar": (128,), "mixed": (128,), "pie": (8,),
    "donut": (48,), "radar": (32,), "scatter": (1000,), "bubble": (1000,), "candle": (500,),
    "ohlc": (80,), "rings": (4,),
}


def batches(args):
    """Rotate the first library per case and round. Optional process isolation for memory profiles."""
    index = args.round
    cases_by_kind = SWIFTUI if args.swiftui else EXTENDED if args.extended else MATRIX
    for kind, (sizes, libs) in cases_by_kind.items():
        for n in sizes:
            if args.live and n not in LIVE_SIZES.get(kind, ()):
                continue
            if args.baseline and kind == "rings":
                libs = ("SU",)
            if args.kinds and kind not in args.kinds:
                continue
            if args.sizes and n not in args.sizes:
                continue
            rotated = libs[index % len(libs):] + libs[:index % len(libs)]
            cases = [f"{lib}:{kind}:{n}" for lib in rotated if lib in args.libraries]
            if args.live and kind == "scatter":
                # PNScatterChart defers its point loop to a separate main-queue job.
                cases = [case for case in cases if not case.startswith("PN:")]
            index += 1
            if args.isolate:
                for case in cases:
                    yield [case]
            elif cases:
                yield cases


def validate_rows(rows, batch, columns):
    """Reject stray libraries and truncated rows before looking up operation-specific fields."""
    expected = set(batch)
    if any(len(r) != len(columns) or ":".join(r[:3]) not in expected for r in rows):
        raise ValueError("Unexpected case or malformed timing row")


def verify(rows, batch, samples):
    """Reject empty output, lost updates or incomplete runs instead of ranking them as fast."""
    validate_rows(rows, batch, COLUMNS)
    for row in rows:
        times = [float(v) for v in row[5:10]]
        if (any(not math.isfinite(v) or v < 0 for v in times) or times[3] <= 0
                or abs(sum(times[:3]) - times[3]) > 0.00003 or int(row[10]) < 1):
            raise ValueError("Invalid or inconsistent timing fields")
    for case in batch:
        lib, kind, size = case.split(":")
        selected = [r for r in rows if r[:3] == [lib,kind,size]]
        phases = ["first","update","redraw"]
        if kind == "interactive":
            phases.extend(["pan","select"])
        if len(selected) != len(phases) * samples:
            raise ValueError(f"{case} unexpected number of samples")
        for phase in phases:
            group = [r for r in selected if r[3] == phase]
            if len(group) != samples or any(int(r[12]) < 100 or int(r[13]) < 30 for r in group):
                raise ValueError(f"{case} {phase} incomplete or blank")
            if [int(r[4]) for r in group] != list(range(samples)):
                raise ValueError(f"{case} {phase} missing or duplicate samples")
        hashes = {phase: [r[-1] for r in selected if r[3] == phase] for phase in phases}
        original = hashes["first"][0]
        changed = hashes["update"][0]
        expected = [changed if i % 2 == 0 else original for i in range(samples)]
        if original == changed or len(set(hashes["first"])) != 1 or hashes["update"] != expected:
            raise ValueError(f"{case} stale or unstable output after changing and restoring the data")
        if set(hashes["redraw"]) != {expected[-1]}:
            raise ValueError(f"{case} repaint differs from the submitted frame")
        for phase in ("pan", "select"):
            if phase in hashes and len(set(hashes[phase])) < 2:
                raise ValueError(f"{case} interaction {phase} did not change the output")


def verify_live(rows, batch, samples):
    """Check the display-clock series separately from the bitmap validation before and after it."""
    validate_rows(rows, batch, LIVE_COLUMNS)
    for case in batch:
        frames = [r for r in rows if r[:3] == case.split(":")]
        if [int(r[3]) for r in frames] != list(range(samples)):
            raise ValueError(f"{case} missing or duplicate live frames")
        for row in frames:
            fields = [float(v) for v in row[4:]]
            if len(fields) != 4 or any(not math.isfinite(v) or v < 0 for v in fields) or fields[0] <= 0:
                raise ValueError(f"{case} invalid display timings")


def run(args):
    """Persist after each batch, keeping console errors in a separate audit log."""
    if args.samples < 2:
        raise ValueError("At least two samples are needed to verify restoration")
    if (args.baseline or args.live) and (args.swiftui or args.extended):
        raise ValueError("Historical and live measurements use the standard matrix")
    if args.live and (args.samples % 2 or args.export):
        raise ValueError("Live runs require an even number of updates and native scale")
    columns = LIVE_COLUMNS if args.live else COLUMNS
    args.output.parent.mkdir(parents=True,exist_ok=True)
    pending = list(batches(args))
    if not pending:
        raise ValueError("No cases selected")
    completed = set()
    if args.resume and args.output.exists():
        with args.output.open() as raw:
            prior = list(csv.reader(raw))
            if not prior or prior[0] != columns:
                raise ValueError(f"Invalid CSV header in {args.output}")
            completed = {":".join(row[:3]) for row in prior[1:]}
            if not completed.issubset({case for batch in pending for case in batch}):
                raise ValueError("Cannot resume a CSV from a different case selection")
            (verify_live if args.live else verify)(prior[1:], completed, args.samples)
    with args.output.open("a" if completed else "w") as raw, args.output.with_suffix(".log").open("a") as log:
        writer = csv.writer(raw, lineterminator="\n")
        if not completed:
            writer.writerow(columns)
        for i, names in enumerate(pending):
            batch = [c for c in names if c not in completed]
            if not batch:
                continue
            log.write(f"START {time.time():.6f} host_load={os.getloadavg()} cases={batch}\n")
            log.flush()
            print(f"{i+1}/{len(pending)} {' '.join(batch)}",flush=True)
            cmd = ["xcrun","simctl","launch","--console","--terminate-running-process",DEVICE,APP,"--cases",str(args.samples)]
            if args.live:
                cmd.append("--live")
            if args.swiftui:
                cmd.append("--swiftui")
            if args.png:
                cmd.append("--png")
            if args.export:
                cmd.append("--export")
            result = subprocess.run(cmd+batch, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=args.timeout)
            log.write(result.stdout)
            log.flush()
            if result.returncode or "END-PEER" not in result.stdout:
                raise RuntimeError(f"Runner stopped in {batch}. See {log.name}")
            rows = [line.split(",")[1:] for line in result.stdout.splitlines() if line.startswith("PEER,")]
            verify(rows,batch,2 if args.live else args.samples)
            if args.live:
                rows = [line.split(",")[1:] for line in result.stdout.splitlines() if line.startswith("LIVE,")]
                verify_live(rows,batch,args.samples)
            writer.writerows(rows)
            raw.flush()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output",type=Path)
    parser.add_argument("--libraries",nargs="+",choices=ALL,default=ALL)
    suite = parser.add_mutually_exclusive_group()
    suite.add_argument("--swiftui",action="store_true",help="Use an equivalent SwiftUI host for both libraries")
    suite.add_argument("--extended",action="store_true",help="Test the feature-specific cases on the current build")
    parser.add_argument("--kinds",nargs="+",choices={**MATRIX, **EXTENDED})
    parser.add_argument("--sizes",nargs="+",type=int)
    parser.add_argument("--samples",type=int,default=11)
    parser.add_argument("--round",type=int,default=0)
    parser.add_argument("--timeout",type=int,default=3600,help="Wall-clock limit in seconds per simulator process")
    parser.add_argument("--resume",action="store_true")
    parser.add_argument("--baseline",action="store_true",help="Skip the JH full-circle option unavailable at 3aeff51")
    parser.add_argument("--png",action="store_true")
    parser.add_argument("--isolate",action="store_true")
    parser.add_argument("--live",action="store_true",help="Run an even number of CADisplayLink updates on the live subset")
    parser.add_argument("--export",action="store_true",help="2x export instead of native display scale")
    run(parser.parse_args())
