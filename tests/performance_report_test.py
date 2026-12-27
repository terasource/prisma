#!/usr/bin/env python3
"""No live process/network needed for benchmark report validation."""
import importlib.util
import pathlib
import unittest

path = pathlib.Path(__file__).resolve().parents[1] / "scripts" / "compare-panel-performance.py"
import sys
sys.path.insert(0, str(path.parent))
spec = importlib.util.spec_from_file_location("performance_report", path)
perf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(perf)


def fixture():
    return "\n".join([
        "Prizma startup | qml_ready_ms=100 first_frame_ms=130 rss_kib=15000",
        "Prizma perf | sample_ms=5000 frames=1 intervals=0 cpu_pct=0.90 frame_interval_ms_p50=n/a frame_interval_ms_p95=n/a rss_kib=15500 phase=idle appearance=normal",
        "Prizma perf | sample_ms=5000 frames=101 intervals=100 cpu_pct=3.5 frame_interval_ms_p50=17.0 frame_interval_ms_p95=20.0 rss_kib=16000 phase=hover appearance=normal",
    ])


class ReportTest(unittest.TestCase):
    def test_sample_schema(self):
        run = perf.parse_scenario(fixture(), False)
        self.assertEqual(run["startup"]["first_frame_ms"], 130)
        self.assertEqual(run["idle"]["rss_kib"], 15500)
        self.assertIsNone(run["idle"]["frame_interval_ms_p95"])
        self.assertEqual(run["hover"]["cpu_pct"], 3.5)

    def test_invalid_metrics(self):
        for old, new in [("cpu_pct=3.5", "cpu_pct=nan"), ("rss_kib=16000", "rss_kib=-1"), ("intervals=100", "intervals=99"), ("first_frame_ms=130", "first_frame_ms=90")]:
            with self.subTest(new=new), self.assertRaises(RuntimeError):
                perf.parse_scenario(fixture().replace(old, new), False)

    def test_median_and_budget(self):
        a = perf.parse_scenario(fixture(), False)
        b = perf.parse_scenario(fixture().replace("cpu_pct=3.5", "cpu_pct=5.5"), False)
        median = perf.summarize([a, b])
        self.assertEqual(median["hover"]["cpu_pct"], 4.5)
        self.assertEqual(perf.check_budget({"normal": median}, {"normal.hover.cpu_pct": 5}), [])
        self.assertEqual(len(perf.check_budget({"normal": median}, {"normal.hover.cpu_pct": 4})), 1)
        with self.assertRaises(ValueError): perf.check_budget({"normal": median}, {"normal.idle.frame_interval_ms_p95": 5})
        with self.assertRaises(ValueError): perf.check_budget({"normal": median}, {"secret": 10})


if __name__ == "__main__":
    unittest.main()
