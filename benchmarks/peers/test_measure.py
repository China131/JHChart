"""Regression tests for the timing pipeline. Run with python3 -B -m unittest discover -s benchmarks/peers."""

import csv
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from argparse import Namespace

from archive import launches, validate
from measure import ALL, COLUMNS, MATRIX, batches, verify, verify_live
from summarize import aggregate, percentile
from report import follow_up, match


def make_rows(name="JH:line:64"):
    """Represent one valid A/B/A sequence and an unchanged retained redraw."""
    hashes = {"first": ("10", "10"), "update": ("20", "10"), "redraw": ("10", "10")}
    if ":interactive:" in name:
        hashes.update(pan=("30", "40"), select=("50", "60"))
    return [name.split(":") + [phase, str(i), "1", "2", "3", "6", "4", "2", "2048", "1000", "120", digest]
            for phase, values in hashes.items() for i, digest in enumerate(values)]


class PipelineTests(unittest.TestCase):
    """Reject invalid speedups before calculating any chart rankings."""

    def test_rotation_and_isolation(self):
        """Changing launch order must leave the case set intact."""
        options = Namespace(round=0, libraries=ALL, isolate=False, baseline=False, kinds=None, sizes=None, live=False, extended=False, swiftui=False)
        first = list(batches(options))
        options.round = 1
        options.isolate = True
        second = list(batches(options))
        self.assertNotEqual(first[0][0], second[0][0])
        self.assertEqual(sorted(sum(first, [])), sorted(sum(second, [])))
        self.assertEqual(len(second), sum(len(sizes) * len(libs) for sizes, libs in MATRIX.values()))
        self.assertEqual(len(set(sum(second, []))), len(second))

    def test_archive_requires_all_planned_samples(self):
        """Reject consistently omitted cases and valid but shortened rotations."""
        with TemporaryDirectory() as folder:
            path = Path(folder) / "run.csv"
            with path.open("w") as target:
                writer = csv.writer(target)
                writer.writerow(COLUMNS)
                writer.writerows(make_rows())
            options = dict(libraries=["JH"], kinds=["line"], sizes=[64])
            self.assertEqual(validate(path, 2, options), ["JH:line:64"])
            with self.assertRaises(ValueError):
                validate(path, 3, options)
            with self.assertRaises(ValueError):
                validate(path, 2, {**options, "sizes": [64,1000]})

    def test_launch_log_resume(self):
        """Use the retried launch's load values and reject a missing simulator launch."""
        with TemporaryDirectory() as folder:
            path = Path(folder) / "run.log"
            path.write_text("START 1 host_load=(1, 2, 3) cases=['JH:line:64']\n"
                            "START 2 host_load=(4, 5, 6) cases=['JH:line:64']\n")
            self.assertEqual(launches(path, ["JH:line:64"])[0]["load1"], 4)
            with self.assertRaises(ValueError):
                launches(path, ["JH:line:64", "SU:line:64"])

    def test_hosted_cases(self):
        """Each preset uses a real SwiftUI hierarchy in both programs."""
        options = Namespace(round=0, libraries=ALL, isolate=False, baseline=False, kinds=None,
                            sizes=None, live=False, extended=False, swiftui=True)
        cases = list(batches(options))
        self.assertEqual(len(cases), 11)
        for pair in cases:
            self.assertEqual({case.split(":")[0] for case in pair}, {"JH", "SU"})

    def test_stale_or_blank(self):
        """Catch empty surfaces, dropped updates, duplicate iterations, unstable first paints and stale redraws."""
        for row, field, bad in [(0, 12, "1"), (0, 13, "0"), (1, -1, "12"), (2, -1, "10"),
                                (3, -1, "11"), (4, -1, "20"), (5, 4, "0"), (0, 0, "DG")]:
            rows = make_rows()
            verify(rows, ["JH:line:64"], 2)
            rows[row][field] = bad
            with self.subTest(row=row, field=field), self.assertRaises(ValueError):
                verify(rows, ["JH:line:64"], 2)

    def test_invalid_timings(self):
        """Reject incomplete or physically inconsistent timings before calculating medians."""
        for field, bad in [(5, "nan"), (6, "-1"), (7, "inf"), (8, "5.5"), (10, "0")]:
            rows = make_rows()
            rows[0][field] = bad
            with self.assertRaises(ValueError):
                verify(rows, ["JH:line:64"], 2)
        with self.assertRaises(ValueError):
            verify(make_rows()[:-1], ["JH:line:64"], 2)
        with self.assertRaises(ValueError):
            verify(make_rows() + [make_rows()[0]], ["JH:line:64"], 2)

    def test_interactions(self):
        """A no-op pan or highlight cannot pass as a fast update."""
        case = "DG:interactive:10000"
        rows = make_rows(case)
        verify(rows, [case], 2)
        rows[-1][-1] = rows[-2][-1]
        with self.assertRaises(ValueError):
            verify(rows, [case], 2)

    def test_display_intervals(self):
        """Only count complete, ordered, nonzero callback intervals."""
        rows = [["JH", "line", "64", str(i), "16.67", "0.5", "0.6", "16.67"] for i in range(2)]
        verify_live(rows, ["JH:line:64"], 2)
        rows[0][4] = "0"
        with self.assertRaises(ValueError):
            verify_live(rows, ["JH:line:64"], 2)

    def test_fastest_peer_per_metric(self):
        """The leading library can differ by percentile, work stage and CPU usage."""
        rows = [dict(kind="bar", count=16, operation="first", library=lib, total_ms_p50=total,
                     total_ms_p95=tail, work_ms_p50=work, cpu_ms_p50=cpu)
                for lib, total, tail, work, cpu in [
                    ("JH", 2, 6, 1, 2), ("DG", 4, 5, 3, 2), ("SU", 3, 8, 1, 3)]]
        best, = [r for r in match(rows) if r["peer"] == "best"]
        self.assertEqual(best["source_total_ms_p50"], "SU")
        self.assertEqual(best["source_total_ms_p95"], "DG")
        self.assertEqual(best["speedup_total_ms_p50"], 1.5)
        self.assertEqual(best["speedup_work_ms_p50"], 1)
        with self.assertRaises(ValueError):
            list(match(rows[:1]))

    def test_follow_up_keeps_all_original_losses(self):
        """Retain higher P95s even if the new host has a different set of difficult workloads."""
        loss = dict(kind="line", count=64, operation="redraw", jh_total_ms_p95=2,
                    peer_total_ms_p95=1, speedup_total_ms_p95=0.5, source_total_ms_p95="SU")
        rows = follow_up([loss, {**loss, "count": 128}, {**loss, "count": 200, "speedup_total_ms_p95": 2}],
                         [{**loss, "jh_total_ms_p95": 0.5}])
        self.assertEqual(len(rows), 4)
        self.assertIn("0.500 / 1.000", rows[2])
        self.assertIn("ChartView", rows[2])
        self.assertIn("128", rows[3])
        self.assertIn("—", rows[3])

    def test_percentiles(self):
        """Retain latency spikes, including the maximum in a short pilot."""
        self.assertEqual(percentile(range(1, 10), 95), 9)
        self.assertEqual(percentile(range(1, 34), 95), 32)
        values = [{"work_ms": 1, "composite_ms": 3, "total_ms": ms, "cpu_ms": 2,
                   "layers": 5, "peak_bytes": 1048576} for ms in (1,2,3,4,100)]
        row, = aggregate({("line", 64, "first", "JH"): values})
        self.assertEqual(row["total_ms_p50"], 3)
        self.assertEqual(row["total_ms_p95"], 100)
        self.assertEqual(row["process_peak_mib"], 1)


if __name__ == "__main__":
    unittest.main()
