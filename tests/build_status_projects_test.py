"""Verify that identical project names do not mix their local build status."""

import hashlib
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


if __name__ == "__main__":
    unittest.main()
