"""Test real local applications in deliberately disposable profiles and displays."""
import argparse
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import threading

from kwin_dock_smoke import run_in_isolated_session, virtual_kwin, wait_for

ROOT = Path(__file__).resolve().parents[1]


@contextmanager
def process(command, log, env=None, cwd=None):
    with log.open("wb") as sink:
        with subprocess.Popen(command, stdout=sink, stderr=sink, start_new_session=True, env=env, cwd=cwd) as child:
            try:
                yield child
            finally:
                if child.poll() is None:
                    os.killpg(child.pid, 15)
                    try:
                        child.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        os.killpg(child.pid, 9)
                        child.wait(timeout=3)


def kate(root, stage):
    plugin_dir = root / "data" / "prizma" / "qt-plugins" / "kf6" / "ktexteditor"
    plugin_dir.mkdir(parents=True)
    shutil.copy2(stage / "share/prizma/qt-plugins/kf6/ktexteditor/prizma_kate.so", plugin_dir)
    data = root / "data" / "kate"
    data.mkdir()
    (data / "anonymous.katesession").write_text("[Kate Plugins]\nprizma_kate=true\n")
    sample = root / "fixture-kate.txt"
    sample.write_text("Prizma isolated document fixture\n")
    with virtual_kwin(root, root / "kwin.log", "prizma-real-provider") as display:
        env = dict(os.environ, **display)
        command = [str(stage / "bin/prizma-kate"), "--new", str(sample)]
        with process(command, root / "kate.log", env=env) as child:
            def opened_files():
                query = subprocess.run(["qdbus6", f"org.kde.kate-{child.pid}", "/PrizmaDocuments",
                                        "app.prizma.Kate.files"], capture_output=True, text=True, timeout=2)
                return query.returncode == 0 and query.stdout.strip() == str(sample)

            wait_for("Kate's real plugin did not return the fixture document", opened_files, timeout=10, process=child)
    print("PASS: real Kate plugin listed only the isolated document")


class FixturePage(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write(b"<title>Prizma local fixture</title>")

    def log_message(self, *_args):
        pass


def browser(root, stage, kind):
    env = dict(os.environ, MOZ_CRASHREPORTER_DISABLE="1")
    subprocess.run([sys.executable, str(ROOT / "integration/setup_live_capture.py"), "--prefix", str(stage)],
                   env=env, check=True, capture_output=True, timeout=8)
    profile = root / f"{kind}-profile"
    profile.mkdir()
    if kind == "chrome":
        # Chrome resolves the per-user native messaging manifest relative to
        # the selected user data directory when it is explicitly overridden.
        destination = profile / "NativeMessagingHosts"
        destination.mkdir()
        shutil.copy2(root / "config/google-chrome/NativeMessagingHosts/app.prizma.tabs.json", destination)
    with ThreadingHTTPServer(("127.0.0.1", 0), FixturePage) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        url = f"http://127.0.0.1:{server.server_port}/prizma-fixture"
        extension = stage / f"share/prizma/browser/{kind}"
        app_log = root / (kind + ".log")
        driver_log = root / "driver.log"
        command = ["node", str(ROOT / "tests/browser_real_driver.js"), kind, str(extension),
                   str(profile), url, str(app_log)]
        try:
            with process(command, driver_log, env=env) as child:
                wait_for("could not load the real browser extension", lambda: "READY" in driver_log.read_text(),
                         timeout=15, process=child)
                sockets = root / "runtime" / "prizma-tabs"

                def snapshot():
                    for path in sockets.glob(kind + ".*.sock"):
                        try:
                            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
                                client.settimeout(2)
                                client.connect(str(path))
                                with client.makefile("r") as data:
                                    result = json.load(data)
                            if result.get("ok") and any(url in w.get("urls", []) for w in result.get("windows", [])):
                                return True
                        except (OSError, ValueError):
                            continue
                    return False

                wait_for("actual native bridge did not return the synthetic local tab", snapshot,
                         timeout=8, process=child)
        finally:
            server.shutdown()
    print(f"PASS: real {kind} extension returned the local fixture through the native host")


def obs(root, probe):
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as reserve:
        reserve.bind(("127.0.0.1", 0))
        port = reserve.getsockname()[1]
    cfg = root / "config/obs-studio/plugin_config/obs-websocket"
    cfg.mkdir(parents=True)
    password = "isolated-prizma-fixture"
    (cfg / "config.json").write_text(json.dumps({"server_enabled": True, "server_port": port,
        "auth_required": True, "server_password": password, "first_load": False, "alerts_enabled": False}))
    with virtual_kwin(root, root / "kwin.log", "prizma-real-provider") as display:
        env = dict(os.environ, **display)
        with process(["obs", "--multi", "--disable-shutdown-check", "--websocket_port", str(port)],
                     root / "obs.log", env=env) as child:
            def listening():
                try:
                    with socket.create_connection(("127.0.0.1", port), timeout=0.1):
                        return True
                except OSError:
                    return False

            wait_for("real OBS did not start its isolated local WebSocket", listening, timeout=14, process=child)
            result = subprocess.run([str(probe), "realObsReadOnly"], capture_output=True, text=True, timeout=15,
                                    env=dict(env, QT_QPA_PLATFORM="offscreen", PRIZMA_OBS_TEST_PORT=str(port),
                                             PRIZMA_OBS_TEST_PASSWORD=password))
            if result.returncode or "0 failed" not in result.stdout:
                raise RuntimeError(result.stdout + result.stderr)
    print("PASS: Prizma negotiated real OBS authentication and read idle outputs without recording or streaming")


def konsole(root):
    with virtual_kwin(root, root / "kwin.log", "prizma-real-provider") as display:
        env = dict(os.environ, **display)
        with process(["konsole", "--separate", "--workdir", str(root)], root / "konsole.log", env=env) as child:
            service = f"org.kde.konsole-{child.pid}"
            def query(method, *args):
                reply = subprocess.run(["qdbus6", service, "/Windows/1", "org.kde.konsole.Window." + method, *args],
                                       capture_output=True, text=True, timeout=2)
                if reply.returncode:
                    return ""
                return reply.stdout.strip()

            first = wait_for("Konsole did not expose its first live tab", lambda: query("currentSession"),
                             timeout=10, process=child)
            second = query("newSession")
            if not second or second == first:
                raise RuntimeError("unable to create a second isolated Konsole tab")
            wait_for("Konsole tab list did not include the fixture tabs",
                     lambda: {first, second} <= set(query("sessionList").splitlines()), timeout=5, process=child)
            query("setCurrentSession", first)
            wait_for("Konsole could not select the original tab by session ID",
                     lambda: query("currentSession") == first, timeout=5, process=child)
    print("PASS: real Konsole selected the original of two isolated tabs by session ID")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("provider", choices=("chrome", "firefox", "kate", "obs", "konsole"))
    parser.add_argument("stage", type=Path)
    parser.add_argument("--isolated", type=Path)
    parser.add_argument("--obs-probe", type=Path)
    args = parser.parse_args()
    stage = args.stage.resolve(strict=True)
    # Never start an actual browser or test service with external network access.
    if {name for _, name in socket.if_nameindex()} != {"lo"}:
        parser.exit(2, "Run with a fresh network namespace and only loopback enabled.\n")
    if not args.isolated:
        return run_in_isolated_session(lambda root: [
            sys.executable, str(Path(__file__).resolve()), args.provider, str(stage), "--isolated", str(root),
            *(["--obs-probe", str(args.obs_probe.resolve())] if args.obs_probe else [])
        ])
    root = args.isolated.resolve()
    if Path(os.environ.get("HOME", "/")).resolve() != root / "home" or not root.name.startswith("prizma-dock-smoke-"):
        parser.exit(2, "Not running in the disposable home.\n")
    state = root / "state"
    if Path(os.environ.get("XDG_STATE_HOME", "/")).resolve() != state or not state.is_dir() or state.is_symlink():
        parser.exit(2, "Not running with the disposable state directory.\n")
    try:
        if args.provider == "kate":
            kate(root, stage)
        elif args.provider == "konsole":
            konsole(root)
        elif args.provider == "obs":
            if not args.obs_probe:
                parser.error("--obs-probe is required for obs")
            obs(root, args.obs_probe.resolve(strict=True))
        else:
            browser(root, stage, args.provider)
        return 0
    except (RuntimeError, TimeoutError, OSError, ValueError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        for log in sorted(root.glob("*.log")):
            print(f"--- {log.name} ---\n" + "\n".join(log.read_text(errors="replace").splitlines()[-14:]), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
