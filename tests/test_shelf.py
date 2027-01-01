import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "shelf.py"


class ShelfTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.env = dict(os.environ)
        self.env["SIRIUS_SHELF_FILE"] = str(base / "shelf.json")
        self.bin = base / "bin"
        self.bin.mkdir()
        # PATH so com os fakes: com /usr/bin, wl-copy/kdeconnect reais
        # instalados quebravam os testes de ausencia honesta.
        self.env["PATH"] = str(self.bin)
        cat = shutil.which("cat")
        if cat:
            (self.bin / "cat").symlink_to(cat)
        self.file = base / "foto teste (1).png"
        self.file.write_bytes(b"png")
        self.file2 = base / "nota.txt"
        self.file2.write_text("oi")
        self.dir = base / "pasta"
        self.dir.mkdir()

    def tearDown(self):
        self.tmp.cleanup()

    def run_shelf(self, *args):
        r = subprocess.run([sys.executable, str(SCRIPT), *args],
                           capture_output=True, text=True, env=self.env)
        return r.returncode, json.loads(r.stdout)

    def fake(self, name, body):
        p = self.bin / name
        p.write_text("#!/bin/sh\n" + body)
        p.chmod(0o755)

    def fake_kde(self, devices):
        lines = "".join(f'echo "- {n}: {i} ({f})"\n' for n, i, f in devices)
        self.fake("kdeconnect-cli",
                  'if [ "$1" = "--list-devices" ]; then\n' + lines +
                  'exit 0\nfi\n'
                  'echo "$@" >> "$SIRIUS_SHELF_FILE.calls"\nexit 0\n')

    def test_add_dedupe_and_status(self):
        code, d = self.run_shelf("add", str(self.file), str(self.file),
                                 str(self.dir), "/nao/existe.png")
        self.assertEqual(code, 0)
        self.assertEqual(len(d["added"]), 2)
        self.assertEqual(d["rejected"][0]["error"], "missing")
        code, d = self.run_shelf("status")
        self.assertEqual([i["name"] for i in d["items"]],
                         ["foto teste (1).png", "pasta"])
        self.assertTrue(d["items"][1]["isDir"])
        self.assertFalse(d["kdeconnect"]["available"])

    def test_remove_clear_prune(self):
        self.run_shelf("add", str(self.file), str(self.file2))
        self.file2.unlink()
        code, d = self.run_shelf("prune")
        self.assertEqual(len(d["items"]), 1)
        code, d = self.run_shelf("remove", str(self.file))
        self.assertEqual(d["items"], [])
        self.run_shelf("add", str(self.file))
        code, d = self.run_shelf("clear")
        self.assertEqual(d["items"], [])

    def test_copy_path_via_stdin_no_shell(self):
        self.fake("wl-copy", 'cat > "$SIRIUS_SHELF_FILE.clip"\n')
        tricky = Path(self.tmp.name) / "$(touch pwned).txt"
        tricky.write_text("x")
        code, d = self.run_shelf("copy-path", str(tricky))
        self.assertEqual(code, 0)
        clip = Path(self.env["SIRIUS_SHELF_FILE"] + ".clip").read_text()
        self.assertEqual(clip, str(tricky))
        self.assertFalse((Path(self.tmp.name) / "pwned").exists())

    def test_copy_path_missing_wl_copy_is_honest(self):
        code, d = self.run_shelf("copy-path", str(self.file))
        self.assertEqual(code, 1)
        self.assertEqual(d["error"], "wl-copy-missing")

    def test_send_single_reachable_device(self):
        self.fake_kde([("Moto G", "abc12345def", "paired and reachable"),
                       ("Velho", "fff000111222", "paired")])
        code, d = self.run_shelf("send", str(self.file))
        self.assertEqual(code, 0)
        self.assertEqual(d["device"]["name"], "Moto G")
        calls = Path(self.env["SIRIUS_SHELF_FILE"] + ".calls").read_text()
        self.assertIn("--device abc12345def --share " + str(self.file), calls)

    def test_send_needs_choice_with_two_devices(self):
        self.fake_kde([("A", "aaaaaaaa1111", "paired and reachable"),
                       ("B", "bbbbbbbb2222", "paired and reachable")])
        code, d = self.run_shelf("send", str(self.file))
        self.assertEqual(code, 1)
        self.assertEqual(d["error"], "choose-device")
        code, d = self.run_shelf("send", "--device", "bbbbbbbb2222",
                                 str(self.file))
        self.assertEqual(code, 0)
        self.assertEqual(d["device"]["name"], "B")

    def test_send_no_device_and_dir_rejected(self):
        self.fake_kde([("A", "aaaaaaaa1111", "paired")])
        code, d = self.run_shelf("send", str(self.file))
        self.assertEqual((code, d["error"]), (1, "no-device"))
        code, d = self.run_shelf("send", str(self.dir))
        self.assertEqual(d["error"], "nothing-to-send")
        self.assertEqual(d["rejected"][0]["error"], "is-dir")

    def test_send_without_kdeconnect_is_honest(self):
        code, d = self.run_shelf("send", str(self.file))
        self.assertEqual((code, d["error"]), (1, "kdeconnect-missing"))

    def test_qml_wiring(self):
        shelf = (ROOT / "modules/shelf/Shelf.qml").read_text()
        self.assertIn("DropArea", shelf)
        self.assertIn("text/uri-list", shelf)
        self.assertIn("sirius-shelf", shelf)
        self.assertNotIn("border.color", shelf)
        shell = (ROOT / "shell.qml").read_text()
        self.assertIn("Shelf {}", shell)
        config = (ROOT / "config/Config.qml").read_text()
        self.assertIn("property bool shelfEnabled: true", config)
        self.assertIn('"shelfEnabled"', config)


if __name__ == "__main__":
    unittest.main()
