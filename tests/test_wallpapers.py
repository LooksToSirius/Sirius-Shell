import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "wallpapers", ROOT / "scripts" / "wallpapers.py")
wallpapers = importlib.util.module_from_spec(spec)
sys.modules["wallpapers"] = wallpapers
spec.loader.exec_module(wallpapers)


class WallpapersTest(unittest.TestCase):
    def test_list_recursive_sorted_with_folder(self):
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "b.jpg").touch()
            Path(tmp, "a.png").touch()
            sub = Path(tmp, "gruvbox")
            sub.mkdir()
            Path(sub, "c.webp").touch()
            Path(tmp, "nota.txt").touch()
            items, error = wallpapers.list_items(tmp)
            self.assertEqual(error, "")
            self.assertEqual([i["name"] for i in items],
                             ["a.png", "b.jpg", "c.webp"])
            self.assertEqual(items[2]["folder"], "gruvbox")
            self.assertFalse(items[0]["thumbReady"])

    def test_list_missing_folder_is_honest(self):
        items, error = wallpapers.list_items("/nao/existe/mesmo")
        self.assertEqual(items, [])
        self.assertNotEqual(error, "")

    def test_prepare_only_window(self):
        items = [{"path": "p%d" % i, "thumb": "t%d" % i,
                  "thumbReady": False} for i in range(30)]
        made = []
        wallpapers.prepare(items, 15, 2,
                           maker=lambda p, t: made.append(p) or True)
        self.assertEqual(made, ["p13", "p14", "p15", "p16", "p17"])
        self.assertTrue(items[15]["thumbReady"])
        self.assertFalse(items[0]["thumbReady"])

    def test_prepare_clamps_center(self):
        items = [{"path": "p0", "thumb": "t0", "thumbReady": False}]
        wallpapers.prepare(items, 99, 8, maker=lambda p, t: True)
        self.assertTrue(items[0]["thumbReady"])

    def test_thumb_path_changes_with_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp, "a.jpg")
            f.write_bytes(b"um")
            first = wallpapers.thumb_path(str(f))
            f.write_bytes(b"dois-dois")
            self.assertNotEqual(first, wallpapers.thumb_path(str(f)))


if __name__ == "__main__":
    unittest.main()
