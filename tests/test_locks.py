import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import locks


class TestLocks(unittest.TestCase):
    def make(self, entries):
        tmp = tempfile.TemporaryDirectory()
        base = Path(tmp.name)
        for name, value in entries.items():
            d = base / name
            d.mkdir()
            (d / "brightness").write_text(str(value))
        self.addCleanup(tmp.cleanup)
        return base

    def test_on_off(self):
        base = self.make({"input0::capslock": 1, "input0::numlock": 0})
        self.assertEqual(locks.read_state(base),
                         {"capslock": True, "numlock": False})

    def test_any_keyboard_on(self):
        base = self.make({"input0::capslock": 0, "input1::capslock": 1})
        self.assertTrue(locks.read_state(base)["capslock"])
        self.assertIsNone(locks.read_state(base)["numlock"])

    def test_no_leds(self):
        base = self.make({})
        self.assertEqual(locks.read_state(base),
                         {"capslock": None, "numlock": None})


if __name__ == "__main__":
    unittest.main()
