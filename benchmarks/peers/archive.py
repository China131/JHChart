#!/usr/bin/env python3
"""Validate the complete study matrix before archiving the raw CSVs and simulator launch conditions."""

import argparse
import ast
import csv
import datetime
import gzip
from pathlib import Path
import re

from measure import ALL, batches
from report import load_run, write_csv

EXPORT_KINDS = "line bar hbar stack mixed scatter pie donut radar noisy points curve axes area rings candle ohlc bubble".split()
EXPORT_SIZES = (10, 16, 128, 1000, 8, 24, 32, 80, 4)


def study():
    """Define all required rotations independently of the observed winners and the CSV contents."""
    yield "alignedbase", 11, dict(baseline=True, libraries=("JH",))
    for i, tag in enumerate("abc"):
        yield f"isolated-{tag}", 11, dict(round=i)
    for i, tag in enumerate("ab"):
        yield f"live-{tag}", 90, dict(round=i, live=True)
    for i, tag in enumerate("abc", start=1):
        yield f"export-{tag}", 21, dict(round=i, kinds=EXPORT_KINDS, sizes=EXPORT_SIZES)
    for i in range(3, 6):
        yield f"tail-{i}", 33, dict(round=i, kinds=("axes", "candle", "mixed", "ohlc", "multi"),
                                  sizes=(10, 16, 80, 96, 500))
    for i in range(3):
        yield f"extended-{i}", 11, dict(round=i, extended=True)
        yield f"hosted-{i}", 11, dict(round=i, swiftui=True)


def validate(path, samples, overrides):
    """Verify isolation order, all expected cases and the per-phase sample count."""
    config = dict(round=0, libraries=ALL, isolate=True, baseline=False, kinds=None, sizes=None,
                  live=False, extended=False, swiftui=False)
    config.update(overrides)
    expected = [case for group in batches(argparse.Namespace(**config)) for case in group]
    rows = load_run(path, live=config["live"])
    if list(rows) != expected:
        raise ValueError(f"{path} differs from the planned case list or launch order")
    for case, records in rows.items():
        observed = len(records) if config["live"] else sum(row[3] == "first" for row in records)
        if observed != samples:
            raise ValueError(f"{path} {case} has {observed} samples, expected {samples}")
    return expected


def launches(log, cases):
    """Read the last successful attempt for each case from an isolated run, including resumed runs."""
    records = {}
    with log.open() as source:
        for line in source:
            entry = re.match(r"START ([.0-9]+) host_load=(.+?) cases=(.+)", line)
            if not entry:
                continue
            case, = ast.literal_eval(entry[3])
            load = ast.literal_eval(entry[2])
            time = datetime.datetime.fromtimestamp(float(entry[1]), datetime.timezone.utc)
            records[case] = dict(file=log.stem, case=case, utc=time.isoformat(timespec="seconds"),
                                 load1=round(load[0], 2), load5=round(load[1], 2), load15=round(load[2], 2))
    if set(records) != set(cases):
        raise ValueError(f"{log} does not cover the cases in the CSV")
    return [records[case] for case in cases]


def main():
    """Check a published study or compress a newly measured one and keep earlier pilot metadata."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Folder containing the input CSVs or published .csv.gz files")
    parser.add_argument("--out", type=Path, help="Archive new CSVs and launch conditions here")
    args = parser.parse_args()
    metadata = []
    data = {}
    for name, samples, overrides in study():
        path = args.folder / (name + (".csv" if args.out else ".csv.gz"))
        cases = validate(path, samples, overrides)
        if args.out:
            metadata.extend(launches(path.with_suffix(".log"), cases))
            data[name] = gzip.compress(path.read_bytes(), compresslevel=9, mtime=0)
        print(f"{name} verified {len(cases)} configurations × {samples} samples per phase")
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
        manifest = args.out / "environment.csv"
        if manifest.exists():
            with manifest.open() as source:
                metadata.extend(row for row in csv.DictReader(source) if row["file"] not in data)
        for name, archive in data.items():
            (args.out / (name + ".csv.gz")).write_bytes(archive)
        write_csv(manifest, metadata)


if __name__ == "__main__":
    main()
