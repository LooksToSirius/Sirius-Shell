import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "scripts/lock-state.py"


class TestLockState(unittest.TestCase):
    def run_cmd(self, cmd, boot="boot-a"):
        env = dict(os.environ, SIRIUS_LOCK_STATE=str(self.path),
                   SIRIUS_BOOT_ID=boot)
        return subprocess.run([sys.executable, str(SCRIPT), cmd],
                              env=env).returncode

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / "state/locked"

    def test_set_check_clear(self):
        self.assertEqual(self.run_cmd("check"), 1)
        self.assertEqual(self.run_cmd("set"), 0)
        self.assertEqual(self.run_cmd("check"), 0)
        self.assertEqual(self.run_cmd("clear"), 0)
        self.assertEqual(self.run_cmd("check"), 1)

    def test_stale_boot_never_locks(self):
        self.run_cmd("set", boot="boot-a")
        self.assertEqual(self.run_cmd("check", boot="boot-b"), 1)


if __name__ == "__main__":
    unittest.main()
