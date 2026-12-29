import json
import os
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TASKS = os.path.join(ROOT, "scripts", "tasks.py")
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import tasks  # noqa: E402


class TasksHelper(unittest.TestCase):
    def test_snapshot_real_proc(self):
        data, cur, total = tasks.snapshot({}, 0, os.getpid())
        self.assertGreater(data["memTotal"], 0)
        self.assertGreater(len(data["procs"]), 0)
        me = [p for p in data["procs"] if p["pid"] == os.getpid()]
        self.assertEqual(len(me), 1)
        self.assertTrue(me[0]["protected"])  # shell-pid protegido
        self.assertGreater(me[0]["rss"], 0)

    def test_kill_pid1_blocked(self):
        r = subprocess.run([sys.executable, TASKS, "kill", "1", "TERM",
                            "--confirmed"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(json.loads(r.stdout)["error"], "blocked")

    def test_kill_protected_needs_confirmation(self):
        r = subprocess.run([sys.executable, TASKS, "kill",
                            str(os.getpid()), "TERM",
                            "--shell-pid", str(os.getpid())],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(json.loads(r.stdout)["error"], "protected")

    def test_kill_disposable_and_pid_reuse_guard(self):
        child = subprocess.Popen(["sleep", "30"])
        try:
            info = tasks.proc_info(child.pid)
            r = subprocess.run([sys.executable, TASKS, "kill",
                                str(child.pid), "TERM",
                                "--starttime", str(info[3] + 1)],
                               capture_output=True, text=True)
            self.assertEqual(json.loads(r.stdout)["error"], "pid-reused")
            r = subprocess.run([sys.executable, TASKS, "kill",
                                str(child.pid), "TERM",
                                "--starttime", str(info[3])],
                               capture_output=True, text=True)
            self.assertTrue(json.loads(r.stdout)["ok"])
            child.wait(timeout=5)
        finally:
            if child.poll() is None:
                child.kill()

    def test_gpu_vram_sem_ocupacao(self):
        with tempfile.TemporaryDirectory() as root:
            dev = os.path.join(root, "drm", "card0", "device")
            os.makedirs(dev)
            for name, value in (("mem_info_vram_used", 840 * 1024 * 1024),
                                ("mem_info_vram_total", 2 * 1024 ** 3)):
                with open(os.path.join(dev, name), "w") as f:
                    f.write(str(value) + "\n")
            gpu = tasks.read_gpu(os.path.join(root, "drm"),
                                 os.path.join(root, "hwmon"))
            self.assertIsNone(gpu["busy"])
            self.assertAlmostEqual(gpu["vram_pct"], 41.0, places=1)
            self.assertIsNone(tasks.read_gpu(
                os.path.join(root, "nada"), os.path.join(root, "hwmon")))


if __name__ == "__main__":
    unittest.main()
