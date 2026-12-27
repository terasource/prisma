#!/usr/bin/env python3
"""Compare Prizma's normal and light appearance with the same synthetic hover sequence."""

import argparse
import json
import math
import platform
import statistics
import os
import signal
from pathlib import Path
import subprocess
import tempfile

from isolated_profile import isolated_environment


VIRTUAL_WAYLAND = r"""
set -eu
socket=prizma-perf-wayland
kwin_wayland --virtual --output-count 1 --width 1100 --height 750 --no-lockscreen --socket "$socket" >kwin.log 2>&1 &
compositor=$!
trap 'kill -KILL "$compositor" 2>/dev/null || true; wait "$compositor" 2>/dev/null || true' EXIT
for attempt in $(seq 1 100); do
    if [ -S "$XDG_RUNTIME_DIR/$socket" ]; then
        WAYLAND_DISPLAY="$socket" QT_QPA_PLATFORM=wayland timeout -k 2s 23s "$@" && exit 0
        status=$?
        tail -25 kwin.log >&2
        exit "$status"
    fi
    kill -0 "$compositor" 2>/dev/null || break
    sleep 0.1
done
cat kwin.log >&2
exit 1
"""


def run_scenario(binary, light, backend, host):
    with tempfile.TemporaryDirectory(prefix="prizma-panel-perf-", ignore_cleanup_errors=True) as temp:
        root = Path(temp)
        env = isolated_environment(root)
        env["PRIZMA_PERF_ISOLATED_ROOT"] = str(root)
        (root / "config" / "kwalletrc").write_text("[Wallet]\nEnabled=false\n")
        env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", QT_QPA_PLATFORMTHEME="generic",
                   QML_DISABLE_DISK_CACHE="1")
        flags = [str(binary), "--perf-scenario"]
        if light:
            flags.append("--perf-light")
        if host == "native-island":
            flags.append("--island-only")
        run = flags if backend == "offscreen" else ["bash", "-c", VIRTUAL_WAYLAND, "prizma-perf", *flags]
        # A helper may inherit file descriptors. Use a regular file so its
        # lifetime cannot hold the caller open after the private session exits.
        output_path = root / "prizma.log"
        with output_path.open("wb") as output:
            result = subprocess.Popen(["dbus-run-session", "--", *run], stdout=output,
                                      stderr=output, env=env, cwd=root, start_new_session=True)
            try:
                result.wait(timeout=40)
            finally:
                try:
                    os.killpg(result.pid, signal.SIGKILL if result.poll() is None else signal.SIGTERM)
                except ProcessLookupError:
                    pass
                if result.poll() is None:
                    result.wait(timeout=5)
        stderr = output_path.read_text(errors="replace")
        if result.returncode:
            raise RuntimeError(stderr.strip() or "Prizma performance scenario failed")
        return parse_scenario(stderr, light)


def parse_scenario(output, light):
    result = {}
    for line in output.splitlines():
        if not line.startswith(("Prizma perf | ", "Prizma startup | ")):
            continue
        try:
            fields = dict(token.split("=", 1) for token in line.split()[3:])
            if line.startswith("Prizma startup | "):
                phase = "startup"
                row = {key: int(fields[key]) for key in ("qml_ready_ms", "first_frame_ms", "rss_kib")}
                if not 0 <= row["qml_ready_ms"] <= row["first_frame_ms"] or row["rss_kib"] <= 0:
                    raise RuntimeError("Invalid startup timing or RSS")
            else:
                phase = fields["phase"]
                row = {key: int(fields[key]) for key in ("sample_ms", "frames", "intervals", "rss_kib")}
                row.update({key: None if fields[key] == "n/a" else float(fields[key])
                            for key in ("cpu_pct", "frame_interval_ms_p50", "frame_interval_ms_p95")})
                if fields["appearance"] != ("light" if light else "normal"):
                    raise RuntimeError("Unexpected scenario appearance")
                if phase not in ("idle", "hover") or row["frames"] < 0 or row["intervals"] != max(0, row["frames"] - 1):
                    raise RuntimeError("Unexpected scenario phase or frame count")
                no_interval = row["intervals"] == 0
                if any((row[key] is None) != no_interval for key in ("frame_interval_ms_p50", "frame_interval_ms_p95")):
                    raise RuntimeError("Missing or fabricated frame interval")
                if not 4500 <= row["sample_ms"] <= 6500 or row["cpu_pct"] is None or row["rss_kib"] <= 0:
                    raise RuntimeError("Unusable CPU sample or RSS")
                if any(value is not None and (not math.isfinite(value) or value < 0) for value in row.values()):
                    raise RuntimeError("Invalid numeric metric")
                if phase == "hover" and not light and no_interval:
                    raise RuntimeError("Normal hover did not produce measurable frame cadence")
            if phase in result:
                raise RuntimeError("Duplicate scenario phase")
            result[phase] = row
        except (KeyError, ValueError, TypeError) as exc:
            raise RuntimeError("Malformed benchmark metrics") from exc
    if list(result) != ["startup", "idle", "hover"]:
        raise RuntimeError("Benchmark must report startup, idle, then hover")
    return result


def summarize(runs):
    # Missing frame cadence remains absent rather than being mistaken for zero.
    medians = {}
    for phase in ("startup", "idle", "hover"):
        medians[phase] = {}
        for metric in runs[0][phase]:
            values = [run[phase][metric] for run in runs]
            medians[phase][metric] = statistics.median(values) if all(value is not None for value in values) else None
    return medians


def check_budget(medians, budget):
    """Absolute user-supplied limits only; no synthetic universal pass score."""
    if not isinstance(budget, dict) or not budget:
        raise ValueError("Budget must be a nonempty object mapping appearance.phase.metric to maximum")
    failures = []
    for key, maximum in budget.items():
        try:
            appearance, phase, metric = key.split(".")
            value = medians[appearance][phase][metric]
        except (ValueError, KeyError, AttributeError) as exc:
            raise ValueError(f"Unknown budget metric: {key}") from exc
        if value is None or isinstance(maximum, bool) or not isinstance(maximum, (int, float)) or not math.isfinite(maximum) or maximum < 0:
            raise ValueError(f"Unavailable metric or invalid limit: {key}")
        if value > maximum:
            failures.append({"metric": key, "median": value, "maximum": maximum})
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path, help="path to the separately built prizma-preview")
    parser.add_argument("--backend", choices=["offscreen", "wayland"], default="offscreen")
    parser.add_argument("--host", choices=["linux", "native", "native-island"], default="linux")
    parser.add_argument("--runs", type=int, default=1, help="independent profile per appearance and run; use at least 3 for comparisons")
    parser.add_argument("--budget", type=Path, help="optional JSON with max median metrics (appearance.phase.metric)")
    args = parser.parse_args()
    if not 1 <= args.runs <= 10:
        parser.error("--runs must be between 1 and 10")
    if args.host != "linux" and args.backend != "offscreen":
        parser.error("native-only preview benchmark is offscreen on Linux")
    binary = args.binary.resolve(strict=True)
    try:
        runs = {"normal": [], "light": []}
        # Alternate appearance order to reduce thermal/cache order bias.
        for index in range(args.runs):
            for appearance in (("normal", "light") if index % 2 == 0 else ("light", "normal")):
                runs[appearance].append(run_scenario(binary, appearance == "light", args.backend, args.host))
        medians = {appearance: summarize(samples) for appearance, samples in runs.items()}
        failures = check_budget(medians, json.loads(args.budget.read_text())) if args.budget else []
        report = {
            "schema": 2, "host": args.host, "backend": args.backend,
            "environment": "private virtual KWin/Wayland, 1100x750 at fixed default scale; Qt software renderer"
                if args.backend == "wayland" else "isolated offscreen Qt software renderer",
            "machine_arch": platform.machine(), "logical_cpus": os.cpu_count(),
            "runs_per_appearance": args.runs,
            "metric": "process CPU percent (one logical core = 100%), RSS KiB, startup from main entry, Qt frameSwapped cadence; not GPU execution or display presentation",
            "runs": runs, "median": medians,
            "budget": {"provided": bool(args.budget), "violations": failures},
        }
    except (OSError, RuntimeError, subprocess.TimeoutExpired, ValueError, KeyError) as exc:
        parser.exit(1, f"Benchmark failed: {exc}\n")
    print(json.dumps(report, indent=2, allow_nan=False))
    return 2 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
