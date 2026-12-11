"""Smoke tests: every script compiles, imports offline, and --help exits 0.

No LAN traffic and no live fan commands: imports run with the socket
entry points blocked, and subprocesses only ever receive ``--help``.
"""

import importlib.util
import socket
import subprocess
import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parent.parent
GENERATOR = ROOT / "generator"

ATOMBERG_SCRIPTS = [
    "atomberg_listen_beacons.py",
    "atomberg_listen_state.py",
    "atomberg_local_discovery.py",
    "atomberg_send_command.py",
]
SCRIPTS = sorted(ROOT.glob("atomberg_*.py")) + sorted(GENERATOR.glob("*.py"))


def _blocked(*args, **kwargs):
    raise AssertionError("network access during import is not allowed")


class TestSmoke(unittest.TestCase):
    def test_expected_atomberg_scripts_present(self):
        found = sorted(p.name for p in ROOT.glob("atomberg_*.py"))
        self.assertEqual(found, sorted(ATOMBERG_SCRIPTS))
        self.assertTrue(list(GENERATOR.glob("*.py")))

    def test_every_script_compiles(self):
        for path in SCRIPTS:
            with self.subTest(script=path.name):
                source = path.read_text(encoding="utf-8")
                compile(source, str(path), "exec")

    def test_every_script_imports_without_network(self):
        saved_path = list(sys.path)
        saved_socket = socket.socket
        saved_create = socket.create_connection
        saved_getaddrinfo = socket.getaddrinfo
        saved_gethostbyname = socket.gethostbyname
        sys.path.insert(0, str(GENERATOR))
        sys.path.insert(0, str(ROOT))
        socket.socket = _blocked
        socket.create_connection = _blocked
        socket.getaddrinfo = _blocked
        socket.gethostbyname = _blocked
        try:
            for path in SCRIPTS:
                with self.subTest(script=path.name):
                    spec = importlib.util.spec_from_file_location(
                        path.stem, path
                    )
                    self.assertIsNotNone(spec)
                    self.assertIsNotNone(spec.loader)
                    module = importlib.util.module_from_spec(spec)
                    sys.modules[path.stem] = module
                    spec.loader.exec_module(module)
        finally:
            socket.socket = saved_socket
            socket.create_connection = saved_create
            socket.getaddrinfo = saved_getaddrinfo
            socket.gethostbyname = saved_gethostbyname
            sys.path[:] = saved_path

    def test_every_script_help_exits_zero(self):
        for path in SCRIPTS:
            with self.subTest(script=path.name):
                result = subprocess.run(
                    [sys.executable, "-B", str(path), "--help"],
                    capture_output=True,
                    text=True,
                    timeout=30,
                    check=False,
                )
                self.assertEqual(
                    result.returncode,
                    0,
                    msg="stdout=%r stderr=%r" % (result.stdout, result.stderr),
                )


if __name__ == "__main__":
    unittest.main()
