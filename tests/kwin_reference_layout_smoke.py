"""Check saved reference layouts and real compositor masks in private Wayland.

Usage: python tests/kwin_reference_layout_smoke.py /path/to/prizma-preview /path/to/session-route-probe
Set PRIZMA_REFERENCE_CAPTURE to a directory for private fixture captures.
Set PRIZMA_REFERENCE_START=1 to additionally test Workspace's native Start;
set PRIZMA_REFERENCE_WORKSPACE_ONLY=1 for a targeted Workspace rerun.
Never run against an installed desktop session. This starts a private KWin
instance, private profile and fake input seat; the panel runs --live-probe.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for
from kwin_dock_output_profile_smoke import surfaces
from kwin_panel_output_smoke import bounds, region_bounds
from kwin_switcher_smoke import CAPTURE

PROFILES = ("clone", "workspace", "smooth", "refract")
OUTPUT_WIDTH = 1100
OUTPUT_HEIGHT = 750


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    os.environ["QT_NO_XDG_DESKTOP_PORTAL"] = "1"
    os.environ["KWIN_SCREENSHOT_NO_PERMISSION_CHECKS"] = "1"
    config = root / "config/Prizma/Prizma.conf"
    applications = root / "data/applications"
    applications.mkdir(parents=True)
    for name in "abc":
        (applications / f"pin{name}.desktop").write_text(
            f"[Desktop Entry]\nType=Application\nName=Pin {name}\nExec=true\nIcon=kate\n")
    profiles = ("workspace",) if os.environ.get("PRIZMA_REFERENCE_WORKSPACE_ONLY") == "1" else PROFILES
    children = []
    active_log = root / "panel.log"
    observed = {}

    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-reference-layout-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", PRIZMA_KWIN_LAYOUT_SMOKE="private")

            def spawn(command, path, **extra):
                with path.open("wb") as out:
                    child = subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out)
                children.append(child)
                return child

            def seed(profile):
                config.write_text(
                    "[panel]\noutput=Virtual-0\n"
                    "[launcher]\npinnedApps=pina.desktop, pinb.desktop, pinc.desktop\n"
                    f"[notch]\nlayoutProfile={profile}\ncustom={{}}\nnotchOnAllOutputs=false\n"
                    "dockOnAllOutputs=false\ndockAutoHide=false\ndockAlwaysHide=false\n"
                    "dockStatus=false\ndockSize=100\nsystemWarnings=false\nrememberTab=false\n")

            def assert_profile(profile):
                found = re.search(r"^layoutProfile=(\w+)$", config.read_text(), re.M)
                if not found or found[1] != profile:
                    raise AssertionError(f"saved layout {profile!r} was lost: {found=}")

            def start(profile, suffix=""):
                nonlocal active_log
                active_log = root / f"panel-{profile}{suffix}.log"
                return spawn([str(binary), "--live-probe", "--normal-mode"], active_log, WAYLAND_DEBUG="client")

            def read():
                return active_log.read_text(errors="replace")

            def rail():
                return region_bounds(named(read()))[0]

            def dock_surface():
                rows = [row for row in surfaces(read())
                        if row["output"] == "Virtual-0" and row["anchor"] == 2 and not row["destroyed"] and row["mask"]]
                if len(rows) == 1:
                    row = rows[0]
                    # Client may resize its surface after KWin configures
                    # it; the latest set_size accompanies the new viewport.
                    sizes = re.findall(rf"zwlr_layer_surface_v1#{row['id']}\.set_size\((\d+), (\d+)\)", read())
                    if sizes:
                        row["requested"] = tuple(map(int, sizes[-1]))
                        return row

            def dock():
                row = dock_surface()
                if row:
                    rect = bounds(row["mask"])
                    width, height = row["requested"]
                    if row["zone"] == 0 and rect[2] <= width and rect[3] <= height:
                        return rect

            def inside(rect):
                l, t, r, b = rect
                return 0 <= l < r <= OUTPUT_WIDTH and 0 <= t < b <= OUTPUT_HEIGHT

            def hidden(rect):
                return inside(rect) and rect[0] > 250 and rect[2] < 850 and rect[3] < 65

            def expanded(rect):
                return inside(rect) and rect[3] > 220 and rect[2] - rect[0] > 350

            def expect(label, measure, predicate, panel):
                try:
                    wait_for(label, lambda: (found := measure()) and predicate(found), timeout=7, process=panel)
                    # Real compositor receives several interpolated masks; take
                    # the stable shape, not the first intermediate animation frame.
                    time.sleep(.55)
                    first = measure()
                    time.sleep(.25)
                    second = measure()
                    if first != second or not second or not predicate(second):
                        raise AssertionError(f"{label}: shape did not settle: {first=} {second=}")
                    return second
                except TimeoutError:
                    raise AssertionError(f"{label}: got {measure()}") from None

            def pointer(*steps):
                return spawn([str(probe), "--pointer", *steps], root / "pointer.log")

            def capture(profile, name):
                folder = os.environ.get("PRIZMA_REFERENCE_CAPTURE")
                if folder:
                    target = Path(folder)
                    target.mkdir(parents=True, exist_ok=True)
                    subprocess.run([sys.executable, "-c", CAPTURE, str(target / f"{profile}-{name}.png")],
                                   env=env, timeout=10, check=True)

            def dimensions(rect):
                return rect[2] - rect[0], rect[3] - rect[1]

            def workspace_edge_dismiss(panel):
                # The wide Workspace landing is only 12px from the physical
                # output edge at this scale. x=1,y=400 is outside its real
                # mask but within the hover tolerance. An actual focus-losing
                # click there must close a pinned page, not act as an internal
                # dialog simply because the hover tolerance remains true.
                moves = pointer("hover", "550", "20", "wait", "3000", "0",
                                "tap", "550", "3", "wait", "1200", "0",
                                "glide", "1", "400", "wait", "900", "0",
                                "tap", "1", "400", "wait", "2500", "0")
                body = expect("Workspace: edge dismissal starts from landing", rail, expanded, panel)
                if not (1 < body[0] < 20 and 0 < 400 < body[3]):
                    raise AssertionError(f"edge fixture no longer tests the near-margin case: {body}")
                # Wait for panel click and pointer exit before the outside
                # click. The page must be held until the latter.
                time.sleep(4.6)
                expect("Workspace: clicked page remains pinned near outer edge", rail, expanded, panel)
                expect("Workspace: outside focus loss at adjacent margin dismisses", rail, hidden, panel)
                if moves.wait(timeout=8):
                    raise AssertionError("Workspace edge dismissal pointer probe failed")

            def workspace_start(panel):
                # Anchor the click to the real mapped workspace bar, not a
                # hardcoded monitor coordinate. Workspace aligns Start left.
                surface = dock_surface()
                width, height = surface["requested"]
                l, t, _, b = bounds(surface["mask"])
                x = round((OUTPUT_WIDTH - width) / 2 + l + 38)
                y = round(OUTPUT_HEIGHT - height + (t + b) / 2)
                before = len(read())
                moves = pointer("left", str(x), str(y), "wait", "4500", "0",
                                "key", "1", "1", "key", "1", "0", "wait", "800", "0")

                def popup():
                    for item in re.finditer(
                            r"xdg_popup#(\d+)\.configure\((-?\d+), (-?\d+), (\d+), (\d+)\)",
                            read()[before:]):
                        popup_id, _, _, w, h = map(int, item.groups())
                        if .65 * OUTPUT_WIDTH <= w <= OUTPUT_WIDTH and .45 * OUTPUT_HEIGHT <= h <= OUTPUT_HEIGHT:
                            return popup_id, w, h
                result = wait_for("Workspace dock Start did not map a wide native popup",
                                  popup, timeout=5, process=panel)
                capture("workspace", "start")
                wait_for("Escape did not close the native Start popup",
                         lambda: f"xdg_popup#{result[0]}.destroy()" in read()[before:], timeout=7, process=panel)
                if moves.wait(timeout=5):
                    raise AssertionError("Workspace Start pointer probe failed")
                print(f"workspace Start native popup {result[1]}x{result[2]}", flush=True)

            window = spawn([str(probe), "--window", "maximized"], root / "maximized.log")
            time.sleep(1)
            for profile in profiles:
                seed(profile)
                panel = start(profile)
                try:
                    initial = expect(f"{profile}: idle", rail, hidden, panel)
                    dock_rect = expect(f"{profile}: mapped dock", dock, inside, panel)
                    capture(profile, "idle")
                    moves = pointer("hover", "550", "20", "wait", "3000", "0",
                                    "glide", "550", "100", "wait", "900", "0",
                                    "tap", "550", "3", "wait", "900", "0",
                                    "glide", "550", "700", "wait", "4500", "0",
                                    "tap", "1", "700", "wait", "1800", "0")
                    body = expect(f"{profile}: idle clock opens landing", rail, expanded, panel)
                    # The pointer can move into the page and click padding,
                    # leaving the page pinned as it moves to the bottom.
                    capture(profile, "landing")
                    time.sleep(6.5)
                    pinned = expect(f"{profile}: clicked landing stays open", rail, expanded, panel)
                    if body != pinned:
                        raise AssertionError(f"{profile}: clicked landing changed bounds {body=} {pinned=}")
                    expect(f"{profile}: outside click closes landing", rail, hidden, panel)
                    if moves.wait(timeout=8):
                        raise AssertionError(f"{profile}: pointer probe failed")
                    observed[profile] = dict(idle=initial, dock=dock_rect, landing=body)
                    print(profile, observed[profile], flush=True)
                    if profile == "workspace":
                        if os.environ.get("PRIZMA_REFERENCE_START") == "1":
                            workspace_start(panel)
                        workspace_edge_dismiss(panel)
                finally:
                    terminate(panel)
                assert_profile(profile)

                # No seed/write between these two application lifetimes.
                panel = start(profile, "-restart")
                try:
                    after = expect(f"{profile}: persisted idle", rail, hidden, panel)
                    after_dock = expect(f"{profile}: persisted dock", dock, inside, panel)
                    if initial != after or dock_rect != after_dock:
                        raise AssertionError(f"{profile}: restart changed layout geometry {initial=} {after=} {dock_rect=} {after_dock=}")
                finally:
                    terminate(panel)
                assert_profile(profile)
            terminate(window)

        # Different profile IDs in QSettings are not sufficient: the actual
        # compositor masks should reflect each reference's major composition.
        landing = {key: dimensions(row["landing"]) for key, row in observed.items()}
        tray = {key: dimensions(row["dock"]) for key, row in observed.items()}
        if profiles == PROFILES and not (landing["clone"][0] < 650 and landing["clone"][1] < 450
                and landing["workspace"][0] > landing["clone"][0] + 200
                and landing["workspace"][1] > landing["clone"][1] + 150
                and landing["smooth"][0] + 120 < landing["refract"][0]
                and landing["smooth"][1] > landing["clone"][1] + 180
                and tray["workspace"][0] > .80 * OUTPUT_WIDTH
                and len(set(tray.values())) == len(PROFILES)):
            raise AssertionError(f"layout choice did not materially change the composition: {landing=} {tray=}")
        if profiles != PROFILES and tray["workspace"][0] <= .80 * OUTPUT_WIDTH:
            raise AssertionError(f"Workspace did not preserve its wide dock: {tray=}")
        print("PASS: saved layouts map compositor input shapes and persist after restart")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{observed=}\n{tail(active_log)[-2500:]}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)
        folder = os.environ.get("PRIZMA_REFERENCE_CAPTURE")
        if folder:
            target = Path(folder)
            target.mkdir(parents=True, exist_ok=True)
            for path in root.glob("panel-*.log"):
                shutil.copyfile(path, target / path.name)


def main():
    if len(sys.argv) == 5 and sys.argv[1] == "--isolated":
        return isolated_run(*map(Path, sys.argv[2:]))
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if not shutil.which(tool)]
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    binaries = [str(Path(path).resolve(strict=True)) for path in sys.argv[1:]]
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), *binaries])


if __name__ == "__main__":
    sys.exit(main())
