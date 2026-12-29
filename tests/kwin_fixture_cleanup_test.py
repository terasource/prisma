"""Exercise only the private profile teardown; no compositor or mounts needed."""
import errno
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import kwin_dock_smoke as smoke


class CleanupTest(unittest.TestCase):
    def check_cleanup(self, error, persistent=False, expected=None):
        original = tempfile.TemporaryDirectory.cleanup
        calls = []

        def cleanup(temp):
            calls.append(temp)
            if len(calls) == 1 or persistent:
                raise error(Path(temp.name))
            return original(temp)

        try:
            with patch.object(tempfile.TemporaryDirectory, "cleanup", cleanup), \
                    patch.object(smoke.time, "sleep"), \
                    patch.object(smoke.subprocess, "run", return_value=SimpleNamespace(returncode=17)):
                if expected is not None:
                    with self.assertRaises(OSError) as caught:
                        smoke.run_in_isolated_session(lambda root: ["unused"])
                    self.assertEqual(caught.exception.errno, expected)
                else:
                    self.assertEqual(smoke.run_in_isolated_session(lambda root: ["unused"]), 17)
                    self.assertFalse(Path(calls[0].name).exists())
            return len(calls)
        finally:
            # The error injection is over. Remove only our own real temporary
            # fixture even when the expected failure terminates cleanup early.
            for temp in set(calls):
                original(temp)

    def test_retries_transient_private_document_portal_error_preserving_process_status(self):
        calls = self.check_cleanup(lambda root: OSError(errno.ENOTCONN, "disconnected", root / "runtime/doc"))
        self.assertEqual(calls, 2)

    def test_retry_after_tempfile_detaches_its_finalizer(self):
        original = tempfile.TemporaryDirectory._rmtree
        calls = []

        def remove(name, *args, **kwargs):
            calls.append(Path(name))
            if len(calls) == 1:
                raise OSError(errno.ENOTCONN, "disconnected", Path(name) / "runtime/doc")
            return original(name, *args, **kwargs)

        # Exercise TemporaryDirectory.cleanup itself, not just a simulated
        # cleanup method: the first attempt can detach the real finalizer.
        with patch.object(tempfile.TemporaryDirectory, "_rmtree", side_effect=remove), \
                patch.object(smoke.time, "sleep"):
            with smoke.isolated_environment() as (root, _):
                self.assertTrue(root.exists())
        self.assertEqual(calls, [root, root])
        self.assertFalse(root.exists())

    def test_other_cleanup_errors_are_not_retried(self):
        calls = self.check_cleanup(lambda root: PermissionError(errno.EACCES, "denied", root / "runtime/doc"),
                                   expected=errno.EACCES)
        self.assertEqual(calls, 1)
        calls = self.check_cleanup(lambda root: OSError(errno.ENOTCONN, "disconnected", root / "runtime/other"),
                                   expected=errno.ENOTCONN)
        self.assertEqual(calls, 1)

    def test_persistent_portal_error_remains_a_failure_with_bounded_retries(self):
        calls = self.check_cleanup(lambda root: OSError(errno.ENOTCONN, "disconnected", root / "runtime/doc"),
                                   persistent=True, expected=errno.ENOTCONN)
        self.assertGreater(calls, 1)
        self.assertLessEqual(calls, 25)


if __name__ == "__main__":
    unittest.main()
