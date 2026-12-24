#!/usr/bin/env python3
"""Compare Prizma's normal and light appearance with the same synthetic hover sequence."""

import argparse
import json
import os
import signal
from pathlib import Path
import subprocess
import tempfile


VIRTUAL_WAYLAND = r"""
set -eu
socket=prizma-perf-wayland
kwin_wayland --virtual --output-count 1 --width 1100 --height 750 --no-lockscreen --socket "$socket" >kwin.log 2>&1 &
compositor=$!
trap 'kill -KILL "$compositor" 2>/dev/null || true; wait "$compositor" 2>/dev/null || true' EXIT
for attempt in $(seq 1 100); do
    if [ -S "$XDG_RUNTIME_DIR/$socket" ]; then
        WAYLAND_DISPLAY="$socket" QT_QPA_PLATFORM=wayland timeout -k 2s 23s "$1" --perf-scenario && exit 0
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


def run_scenario(binary, light, backend):
    with tempfile.TemporaryDirectory(prefix="prizma-panel-perf-", ignore_cleanup_errors=True) as temp:
        root = Path(temp)
        env = dict(os.environ)
        for name in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "DBUS_SESSION_BUS_ADDRESS",
                     "DBUS_SESSION_BUS_PID", "SESSION_MANAGER", "XAUTHORITY", "QT_SCALE_FACTOR",
                     "QT_SCREEN_SCALE_FACTORS", "QT_PLUGIN_PATH", "QML_IMPORT_PATH", "QML2_IMPORT_PATH"):
            env.pop(name, None)
        for key, name in (("HOME", "home"), ("XDG_CONFIG_HOME", "config"), ("XDG_DATA_HOME", "data"),
                          ("XDG_CACHE_HOME", "cache"), ("XDG_STATE_HOME", "state"), ("XDG_RUNTIME_DIR", "runtime")):
            directory = root / name
            directory.mkdir(mode=0o700)
            env[key] = str(directory)
        config = root / "config" / "Prizma"
        config.mkdir()
        (config / "Prizma.conf").write_text(f"[notch]\nlowEffects={str(light).lower()}\n")
        (root / "config" / "kwalletrc").write_text("[Wallet]\nEnabled=false\n")
        env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", QT_QPA_PLATFORMTHEME="generic")
        run = [str(binary), "--perf-scenario"] if backend == "offscreen" else [
            "bash", "-c", VIRTUAL_WAYLAND, "prizma-perf", str(binary)
        ]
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
        samples = []
        for line in stderr.splitlines():
            if not line.startswith("Prizma perf | "):
                continue
            fields = dict(token.split("=", 1) for token in line.split()[3:])
            sample = {key: fields[key] for key in ("phase", "appearance")}
            sample.update({key: int(fields[key]) for key in ("sample_ms", "frames", "intervals")})
            sample.update({key: None if fields[key] == "n/a" else float(fields[key])
                           for key in ("cpu_pct", "frame_interval_ms_p50", "frame_interval_ms_p95")})
            if sample["intervals"] != max(0, sample["frames"] - 1):
                raise RuntimeError("Unexpected interval count during benchmark")
            no_interval = not sample["intervals"]
            if any((sample[key] is None) != no_interval for key in ("frame_interval_ms_p50", "frame_interval_ms_p95")):
                raise RuntimeError("A sample without consecutive frames must not claim frame timings")
            if not 4500 <= sample["sample_ms"] <= 6500 or sample["cpu_pct"] is None:
                raise RuntimeError("No usable CPU sample during benchmark")
            samples.append(sample)
        if [sample["phase"] for sample in samples] != ["idle", "hover"]:
            raise RuntimeError("Benchmark did not report both idle and hover")
        want = "light" if light else "normal"
        if any(sample["appearance"] != want for sample in samples):
            raise RuntimeError(f"Expected {want} appearance")
        if not light and not samples[1]["intervals"]:
            raise RuntimeError("Normal hover did not produce measurable frame cadence")
        return samples


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path, help="path to the separately built prizma-preview")
    parser.add_argument("--backend", choices=["offscreen", "wayland"], default="offscreen")
    args = parser.parse_args()
    binary = args.binary.resolve(strict=True)
    try:
        report = {
            "environment": "private virtual KWin/Wayland, 1100x750 at fixed default scale; Qt software renderer"
                if args.backend == "wayland" else "isolated offscreen Qt software renderer",
            "metric": "Qt frameSwapped cadence, not display presentation or GPU execution time",
            "normal": run_scenario(binary, light=False, backend=args.backend),
            "light": run_scenario(binary, light=True, backend=args.backend),
        }
    except (OSError, RuntimeError, subprocess.TimeoutExpired, ValueError, KeyError) as exc:
        parser.exit(1, f"Benchmark failed: {exc}\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
