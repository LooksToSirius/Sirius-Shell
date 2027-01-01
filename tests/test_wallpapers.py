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
            own = [i for i in items if i["folder"] in ("", "gruvbox")]
            self.assertEqual([i["name"] for i in own],
                             ["a.png", "b.jpg", "c.webp"])
            self.assertEqual(own[2]["folder"], "gruvbox")
            self.assertFalse(own[0]["thumbReady"])

    def test_list_missing_folder_is_honest(self):
        items, error = wallpapers.list_items("/nao/existe/mesmo")
        self.assertEqual(items, [])
        self.assertNotEqual(error, "")

    def test_bundled_only_mode(self):
        # Boas-vindas de quem nao tem pasta de wallpapers: so os
        # embutidos, sem erro e sem arquivo do usuario misturado.
        import contextlib
        import io
        import json
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = wallpapers.main(["wallpapers.py", "list", "--bundled"])
        self.assertEqual(rc, 0)
        d = json.loads(buf.getvalue())
        self.assertEqual(d["error"], "")
        for it in d["items"]:
            self.assertIn(it["folder"],
                          ("Sirius", "Extras", "Sirius animado"))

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


class OnlineWallpapersTest(unittest.TestCase):
    def test_parse_only_cc0_pdm_landscape(self):
        data = {"results": [
            {"title": "ok", "license": "cc0", "url": "https://x/a.jpg",
             "thumbnail": "https://x/t.jpg", "width": 1920, "height": 1080},
            {"title": "by", "license": "by", "url": "https://x/b.jpg",
             "width": 1920, "height": 1080},
            {"title": "tall", "license": "pdm", "url": "https://x/c.jpg",
             "width": 800, "height": 1200},
        ]}
        items = wallpapers.parse_openverse(data)
        self.assertEqual([i["name"] for i in items], ["ok"])
        self.assertEqual(items[0]["license"], "CC0")

    def test_download_validates_image_and_size(self):
        import io
        class Resp(io.BytesIO):
            def __enter__(self): return self
            def __exit__(self, *a): pass
        with tempfile.TemporaryDirectory() as tmp:
            path, err = wallpapers.online_download(
                "https://x/a.jpg", tmp, "Teste Um",
                opener=lambda req, timeout=0: Resp(b"\xff\xd8body"))
            self.assertEqual(err, "")
            self.assertTrue(os.path.isfile(path))
            path, err = wallpapers.online_download(
                "https://x/a.jpg", tmp, "html",
                opener=lambda req, timeout=0: Resp(b"<html>404"))
            self.assertEqual(path, "")
            self.assertNotEqual(err, "")

    def test_bundled_sirius_wallpapers_listed(self):
        with tempfile.TemporaryDirectory() as tmp:
            items, err = wallpapers.list_items(tmp)
            sirius = [i for i in items if i["folder"] == "Sirius"]
            self.assertGreaterEqual(len(sirius), 10)
