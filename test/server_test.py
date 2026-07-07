#!/usr/bin/env python3
"""Protocol tests for imagepaste-server: one live server per scenario,
real HTTP requests, a stub clipboard reader instead of pngpaste."""

import http.client
import os
import stat
import subprocess
import sys
import tempfile
import time
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SERVER = os.path.join(REPO, "bin", "imagepaste-server")
PNG = b"\x89PNG\r\n\x1a\n" + b"fake-png-body"
TOKEN = "test-token-value"


def write_stub_reader(path, has_image):
    """Reader contract: write PNG to $1 and exit 0, or exit 1 for no image."""
    if has_image:
        # octal escapes: binary must not round-trip through the environment
        body = "#!/bin/sh\nprintf '\\211PNG\\r\\n\\032\\nfake-png-body' > \"$1\"\n"
    else:
        body = "#!/bin/sh\nexit 1\n"
    with open(path, "w") as f:
        f.write(body)
    os.chmod(path, os.stat(path).st_mode | stat.S_IEXEC)


class ServerHarness:
    def __init__(self, mode="always", has_image=True, port=0):
        self.dir = tempfile.mkdtemp()
        self.port = port or self._free_port()
        with open(os.path.join(self.dir, "token"), "w") as f:
            f.write(TOKEN + "\n")
        reader = os.path.join(self.dir, "reader")
        write_stub_reader(reader, has_image)
        env = dict(
            os.environ,
            IMAGEPASTE_CONFIG_DIR=self.dir,
            IMAGEPASTE_PORT=str(self.port),
            IMAGEPASTE_MODE=mode,
            IMAGEPASTE_READ_IMAGE_CMD=reader,
        )
        self.proc = subprocess.Popen(
            [sys.executable, SERVER], env=env, stderr=subprocess.PIPE
        )
        self._wait_ready()

    @staticmethod
    def _free_port():
        import socket
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            return s.getsockname()[1]

    def _wait_ready(self):
        for _ in range(50):
            try:
                self.get("/")
                return
            except OSError:
                time.sleep(0.1)
        raise RuntimeError("server did not start")

    def get(self, path="/image", token=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        headers = {"X-ImagePaste-Token": token} if token else {}
        conn.request("GET", path, headers=headers)
        resp = conn.getresponse()
        body = resp.read()
        conn.close()
        return resp.status, body, dict(resp.getheaders())

    def arm(self, seconds=5):
        subprocess.run(
            [sys.executable, SERVER, "arm", str(seconds)],
            env=dict(os.environ, IMAGEPASTE_CONFIG_DIR=self.dir),
            check=True,
            capture_output=True,
        )

    def stop(self):
        self.proc.terminate()
        self.proc.wait(timeout=5)
        self.proc.stderr.close()


class TestProtocol(unittest.TestCase):
    def run_server(self, **kwargs):
        server = ServerHarness(**kwargs)
        self.addCleanup(server.stop)
        return server

    def test_no_token_is_403(self):
        status, _, _ = self.run_server().get()
        self.assertEqual(status, 403)

    def test_bad_token_is_403(self):
        status, _, _ = self.run_server().get(token="wrong")
        self.assertEqual(status, 403)

    def test_image_is_200_png(self):
        status, body, headers = self.run_server().get(token=TOKEN)
        self.assertEqual(status, 200)
        self.assertEqual(headers.get("Content-Type"), "image/png")
        self.assertTrue(body.startswith(b"\x89PNG\r\n\x1a\n"))

    def test_no_image_is_404(self):
        status, _, _ = self.run_server(has_image=False).get(token=TOKEN)
        self.assertEqual(status, 404)

    def test_other_path_is_404(self):
        status, _, _ = self.run_server().get("/other", token=TOKEN)
        self.assertEqual(status, 404)

    def test_armed_mode_disarmed_is_409(self):
        status, _, _ = self.run_server(mode="armed").get(token=TOKEN)
        self.assertEqual(status, 409)

    def test_armed_mode_is_one_shot(self):
        server = self.run_server(mode="armed")
        server.arm()
        self.assertEqual(server.get(token=TOKEN)[0], 200)
        self.assertEqual(server.get(token=TOKEN)[0], 409)

    def test_broken_reader_is_500_not_404(self):
        server = self.run_server()
        os.unlink(os.path.join(server.dir, "reader"))
        status, body, _ = server.get(token=TOKEN)
        self.assertEqual(status, 500)
        self.assertIn(b"reader failed", body)

    def test_server_header_hides_python_version(self):
        _, _, headers = self.run_server().get(token=TOKEN)
        self.assertNotIn("Python", headers.get("Server", ""))


if __name__ == "__main__":
    unittest.main()
