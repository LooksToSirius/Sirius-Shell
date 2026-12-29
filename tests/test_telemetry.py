import importlib.util
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "telemetry", os.path.join(ROOT, "scripts", "telemetry.py"))
telemetry = importlib.util.module_from_spec(spec)
spec.loader.exec_module(telemetry)


class Telemetry(unittest.TestCase):
    def test_pct_delta(self):
        self.assertIsNone(telemetry.pct_delta(None, (50, 100)))
        self.assertIsNone(telemetry.pct_delta((50, 100), (50, 100)))
        self.assertEqual(telemetry.pct_delta((50, 100), (75, 200)), 75.0)
        self.assertEqual(telemetry.pct_delta((0, 0), (0, 100)), 100.0)
        self.assertEqual(telemetry.pct_delta((0, 0), (100, 100)), 0.0)

    def test_disk_candidates(self):
        self.assertEqual(telemetry.disk_candidates("sda2"), ["sda2", "sda"])
        self.assertEqual(telemetry.disk_candidates("nvme0n1p3"),
                         ["nvme0n1p3", "nvme0n1"])
        self.assertEqual(telemetry.disk_candidates("mmcblk0p2"),
                         ["mmcblk0p2", "mmcblk0"])
        self.assertEqual(telemetry.disk_candidates(None), [])

    def test_snapshot_shape(self):
        data, state = telemetry.snapshot({}, 0)
        for key in ("cpu", "cores", "freq_mhz", "mem", "gpu", "net",
                    "disk", "temps", "load", "processes", "uptime",
                    "kernel"):
            self.assertIn(key, data)
        self.assertIsNone(data["cpu"])  # primeiro tick nao tem delta
        self.assertTrue(data["cores"])
        self.assertTrue(all(c is None for c in data["cores"]))
        if data["mem"]:
            self.assertGreater(data["mem"]["total"], 0)
            self.assertGreaterEqual(data["mem"]["pct"], 0)
            self.assertLessEqual(data["mem"]["pct"], 100)
        data2, _ = telemetry.snapshot(state, 1.0)
        if data2["cpu"] is not None:
            self.assertGreaterEqual(data2["cpu"], 0)
            self.assertLessEqual(data2["cpu"], 100)


if __name__ == "__main__":
    unittest.main()
