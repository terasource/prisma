"""Optional end-to-end smoke test against a loopback HTTPS server.
Only a generated, silent test pattern is served; no external video is fetched.
Usage: python tests/video_download_tls_test.py /path/to/video-download-test
"""
import http.server
import os
from pathlib import Path
import ssl
import subprocess
import sys
import tempfile
import threading

with tempfile.TemporaryDirectory(prefix="prisma-video-tls-") as temporary:
    root = Path(temporary)
    fixture, cert, key = root / "fixture.mp4", root / "cert.pem", root / "key.pem"
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "lavfi",
                    "-i", "testsrc=size=64x64:rate=8", "-t", "0.5", "-an", "-c:v", "libx264",
                    "-threads", "1", "-pix_fmt", "yuv420p", str(fixture)], check=True)
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
                    "-keyout", str(key), "-out", str(cert), "-days", "1", "-subj", "/CN=localhost",
                    "-addext", "subjectAltName=DNS:localhost"], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    payload = fixture.read_bytes()

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path != "/fixture.mp4":
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "video/mp4")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert, key)
        server.socket = context.wrap_socket(server.socket, server_side=True)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            env = {**os.environ, "PRISMA_VIDEO_TLS_PORT": str(server.server_port),
                   "PRISMA_VIDEO_TLS_CERT": str(cert), "PRISMA_VIDEO_TLS_FIXTURE": str(fixture)}
            subprocess.run([str(Path(sys.argv[1]).resolve()), "localTlsVideo"], env=env,
                           check=True, timeout=20)
        finally:
            server.shutdown()
            thread.join()
