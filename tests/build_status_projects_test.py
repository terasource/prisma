"""Verify that identical project names do not mix their local build status."""

import hashlib
import importlib.util
import time
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


WRAPPER = Path(__file__).resolve().parents[1] / "integration" / "prizma_build_status.py"


class ProjectBuildStatusTest(unittest.TestCase):
    def test_projects_are_isolated_and_directory_paths_are_not_written(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            data = root / "data"
            env = dict(os.environ, XDG_DATA_HOME=str(data))
            first, second = (root / scope / "game" for scope in ("one", "two"))
            for project in (first, second):
                (project / "build").mkdir(parents=True)
            (first / ".git").touch()
            build_status = data / "prizma" / "build-status"

            def run(cwd, code, explicit=None, kind="build"):
                option = ["--project-root", str(explicit)] if explicit else []
                return subprocess.run([sys.executable, str(WRAPPER), *option, kind, "--",
                                       sys.executable, "-c", f"raise SystemExit({code})"], cwd=cwd, env=env,
                                      stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=5)

            def result(project):
                key = hashlib.sha256(os.fsencode(project.resolve())).hexdigest()
                record = (build_status / "projects" / key / "latest.json").read_text()
                self.assertNotIn(str(project), record)
                return json.loads(record)

            self.assertEqual(run(first / "build", 3).returncode, 3)
            self.assertEqual(run(second / "build", 0, second).returncode, 0)
            self.assertEqual(result(first)["exitCode"], 3)
            self.assertEqual(result(second)["exitCode"], 0)
            self.assertNotEqual(result(first)["log"], result(second)["log"])
            self.assertEqual(run(first / "build", 7, kind="test").returncode, 7)
            self.assertEqual(run(first / "build", 0).returncode, 0)
            key = hashlib.sha256(os.fsencode(first.resolve())).hexdigest()
            for scope in (build_status, build_status / "projects" / key):
                build = json.loads((scope / "latest-build.json").read_text())
                test = json.loads((scope / "latest-test.json").read_text())
                self.assertEqual((build["kind"], build["exitCode"]), ("build", 0))
                self.assertEqual((test["kind"], test["exitCode"]), ("test", 7))
                self.assertNotEqual(build["log"], test["log"])
            self.assertEqual(run(second, 0, first).returncode, 2)
            self.assertEqual(json.loads((build_status / "latest.json").read_text())["exitCode"], 0)

    def test_history_writer_bounded_and_completed_never_resurrects(self):
        spec = importlib.util.spec_from_file_location("fixture_build_status", WRAPPER)
        wrapper = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(wrapper)
        if wrapper.fcntl is None:
            self.skipTest("POSIX fixture lock boundary")
        with tempfile.TemporaryDirectory() as temp:
            scope = Path(temp)
            now = round(time.time()*1000)
            def row(i, state, age=0):
                run = f"{i:032x}"
                r = {"version":2,"kind":"build","project":"Fixture","runId":run,"state":state,
                     "startedAt":now-1000-age,"updatedAt":now-age,"durationMs":1000,"log":run+".log"}
                if state == "finished": r.update(finishedAt=now-age,exitCode=0)
                return r
            for i in range(20): wrapper.record_run(scope,row(i,"finished",20-i))
            for i in range(20,30): wrapper.record_run(scope,row(i,"running",30-i))
            wrapper.record_run(scope,row(100,"running",31000))
            wrapper.record_run(scope,row(19,"running"))
            records = json.loads((scope/"history-v2.json").read_text())["runs"]
            self.assertEqual(sum(r["state"]=="finished" for r in records),16)
            self.assertEqual(sum(r["state"]=="running" for r in records),8)
            self.assertTrue(any(r["runId"]==f"{19:032x}" and r["state"]=="finished" for r in records))
            self.assertFalse(any(r["runId"]==f"{100:032x}" for r in records))

    def test_running_and_finished_history_are_scoped_and_distinct(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            data = root / "data"
            project = root / "fixture"
            project.mkdir()
            env = dict(os.environ, XDG_DATA_HOME=str(data))
            command = [sys.executable, str(WRAPPER), "build", "--", sys.executable, "-c", "import time; time.sleep(0.8)"]
            child = subprocess.Popen(command, cwd=project, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            key = hashlib.sha256(os.fsencode(project.resolve())).hexdigest()
            scope = data / "prizma" / "build-status" / "projects" / key
            try:
                deadline = time.monotonic() + 3
                while not (scope / "history-v2.json").exists() and time.monotonic() < deadline:
                    time.sleep(0.025)
                running = json.loads((scope / "history-v2.json").read_text())["runs"][0]
                self.assertEqual(running["state"], "running")
                self.assertNotIn("exitCode", running)
                self.assertNotIn(str(project), json.dumps(running))
                self.assertEqual(child.wait(timeout=5), 0)
                finished = json.loads((scope / "history-v2.json").read_text())["runs"][0]
                self.assertEqual(finished["state"], "finished")
                self.assertEqual(finished["runId"], running["runId"])
                self.assertEqual(finished["exitCode"], 0)
                self.assertGreaterEqual(finished["durationMs"], 600)
                subprocess.run([sys.executable, str(WRAPPER), "test", "--", sys.executable, "-c", "raise SystemExit(3)"], cwd=project, env=env, check=False, timeout=5)
                records = json.loads((scope / "history-v2.json").read_text())["runs"]
                self.assertEqual({row["kind"] for row in records}, {"build", "test"})
                self.assertEqual(len({row["runId"] for row in records}), 2)
            finally:
                if child.poll() is None:
                    child.terminate()
                child.communicate(timeout=5)


if __name__ == "__main__":
    unittest.main()
