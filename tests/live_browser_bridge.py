"""Exercise the real native-messaging host with a synthetic browser."""

import json
import os
from pathlib import Path
import select
import socket
import struct
import subprocess
import sys
import tempfile
import time
import unittest


class BrowserBridgeTest(unittest.TestCase):
    def test_snapshot_is_requested_on_demand_and_returns_new_tab(self):
        host = Path(__file__).resolve().parents[1] / "integration/browser_host.py"
        with tempfile.TemporaryDirectory() as runtime:
            env = dict(os.environ, XDG_RUNTIME_DIR=runtime)
            with subprocess.Popen(
                [sys.executable, str(host), "chrome-extension://fixture/"],
                env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            ) as process:
                try:
                    deadline = time.monotonic() + 3
                    paths = []
                    while not paths and time.monotonic() < deadline:
                        paths = list(Path(runtime).glob("prizma-tabs/*.sock"))
                        if not paths:
                            time.sleep(0.02)
                    self.assertEqual(len(paths), 1)
                    self.assertFalse(select.select([process.stdout], [], [], 0)[0])
                    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
                        client.settimeout(2)
                        client.connect(str(paths[0]))
                        self.assertTrue(select.select([process.stdout], [], [], 2)[0])
                        size, = struct.unpack("=I", process.stdout.read(4))
                        request = json.loads(process.stdout.read(size))
                        self.assertEqual(request["type"], "snapshot")
                        page = "https://opened-just-now.example/"
                        reply = json.dumps({
                            "id": request["id"], "ok": True,
                            "windows": [{"urls": [page]}],
                        }).encode()
                        process.stdin.write(struct.pack("=I", len(reply)) + reply)
                        process.stdin.flush()
                        result = json.load(client.makefile("r"))
                    self.assertEqual(result["windows"][0]["urls"], [page])
                    self.assertEqual(result["kind"], "chrome")
                finally:
                    process.stdin.close()
                    process.wait(timeout=3)


if __name__ == "__main__":
    unittest.main()
