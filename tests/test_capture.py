import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "capture", ROOT / "scripts" / "capture.py")
capture = importlib.util.module_from_spec(spec)
sys.modules["capture"] = capture
spec.loader.exec_module(capture)


class CaptureTest(unittest.TestCase):
    def test_geometry(self):
        self.assertEqual(capture.parse_geometry("10,20 300x200"),
                         (10, 20, 300, 200))
        self.assertEqual(capture.format_geometry((10, 20, 300, 200)),
                         "10,20 300x200")
        self.assertIsNone(capture.parse_geometry("10,20 1x200"))
        self.assertIsNone(capture.parse_geometry("slurp falhou"))
        self.assertIsNone(capture.parse_geometry(""))

    def test_default_dir_respects_xdg_pictures(self):
        with tempfile.TemporaryDirectory() as home:
            pictures = os.path.join(home, "Imagens")
            with mock.patch.dict(os.environ,
                                 {"XDG_PICTURES_DIR": pictures}, clear=False):
                self.assertEqual(capture.resolve_dir(""),
                                 os.path.join(pictures, "Screenshots"))

    def test_default_dir_reads_user_dirs(self):
        with tempfile.TemporaryDirectory() as home:
            cfg = os.path.join(home, ".config")
            os.makedirs(cfg)
            with open(os.path.join(cfg, "user-dirs.dirs"), "w") as fh:
                fh.write('XDG_PICTURES_DIR="$HOME/Imagens"\n')
            env = {"HOME": home, "XDG_CONFIG_HOME": cfg}
            with mock.patch.dict(os.environ, env, clear=False):
                os.environ.pop("XDG_PICTURES_DIR", None)
                with mock.patch.object(capture, "HOME", home):
                    self.assertEqual(
                        capture.resolve_dir(""),
                        os.path.join(home, "Imagens", "Screenshots"))

    def test_configured_dir_is_exact(self):
        self.assertEqual(capture.resolve_dir("~/Prints"),
                         os.path.join(os.path.expanduser("~"), "Prints"))

    def test_unique_path_never_overwrites(self):
        with tempfile.TemporaryDirectory() as tmp:
            first = capture.unique_path(tmp, "captura", "png", now=0)
            Path(first).touch()
            second = capture.unique_path(tmp, "captura", "png", now=0)
            self.assertNotEqual(first, second)
            self.assertTrue(second.endswith("-2.png"))

    def test_active_window_geometry(self):
        class Out:
            stdout = '{"at":[5,6],"size":[800,600]}'
        with mock.patch.object(capture.shutil, "which",
                               return_value="/usr/bin/hyprctl"):
            geom = capture.active_window_geometry(
                run=lambda *a, **k: Out())
        self.assertEqual(geom, (5, 6, 800, 600))

    def test_shot_without_grim_says_what_is_missing(self):
        args = mock.Mock(mode="full", geometry="", dir="", format="png",
                         copy=True, annotate=False)
        with mock.patch.object(capture.shutil, "which", return_value=None):
            with mock.patch.object(capture, "emit") as emit:
                self.assertEqual(capture.shot(args), 1)
        self.assertEqual(emit.call_args[0][0]["missing"], ["grim"])

    def test_shot_region_needs_valid_geometry(self):
        args = mock.Mock(mode="region", geometry="", dir="", format="png",
                         copy=True, annotate=False)
        with mock.patch.object(capture.shutil, "which",
                               return_value="/usr/bin/grim"):
            with mock.patch.object(capture, "emit") as emit:
                self.assertEqual(capture.shot(args), 1)
        self.assertIn("geometria", emit.call_args[0][0]["error"])


if __name__ == "__main__":
    unittest.main()


class CaptureKeepsMenusOpenTest(unittest.TestCase):
    def test_capture_never_closes_open_menus(self):
        bar = (ROOT / "modules" / "bar" / "Bar.qml").read_text()
        self.assertNotIn("closeOthers(""); capture.", bar)
