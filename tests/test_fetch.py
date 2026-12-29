"""Widget fetch: dados reais do sistema, sem chute.

scripts/fetch.py le os-release/uptime/pacotes do disco e shell/WM/
terminal do ambiente ou do que a Sirius configurou. Campo que nao
da pra saber volta vazio (o widget mostra —), nunca inventado.
"""
import importlib.util
import os
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "fetch", ROOT / "scripts" / "fetch.py")
fetch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fetch)


class FetchParsing(unittest.TestCase):
    def test_os_release_pretty_name(self):
        text = 'NAME="Arch Linux"\nPRETTY_NAME="Arch Linux"\nID=arch\n'
        self.assertEqual(fetch.parse_os_release(text), "Arch Linux")

    def test_os_release_falls_back_to_name(self):
        self.assertEqual(fetch.parse_os_release("NAME=Debian\n"), "Debian")
        self.assertEqual(fetch.parse_os_release("# nada\n"), "")

    def test_format_uptime(self):
        self.assertEqual(fetch.format_uptime(42 * 60), "42m")
        self.assertEqual(fetch.format_uptime(4 * 3600 + 12 * 60), "4h 12m")
        self.assertEqual(
            fetch.format_uptime(3 * 86400 + 4 * 3600 + 12 * 60),
            "3d 4h 12m")
        self.assertEqual(fetch.format_uptime(-1), "")

    def test_detect_wm(self):
        self.assertEqual(
            fetch.detect_wm({"HYPRLAND_INSTANCE_SIGNATURE": "x"}),
            "Hyprland")
        self.assertEqual(
            fetch.detect_wm({"XDG_CURRENT_DESKTOP": "KDE"}), "KDE")
        self.assertEqual(fetch.detect_wm({}), "")

    def test_count_packages_pacman_dir(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name in ("a-1.0-1", "b-2.0-1"):
                os.mkdir(os.path.join(tmp, name))
            Path(tmp, "arquivo-solto").write_text("x")
            n, manager = fetch.count_packages(
                pacman_local=tmp, dpkg_status=os.path.join(tmp, "nope"))
            self.assertEqual((n, manager), (2, "pacman"))

    def test_count_packages_dpkg_status(self):
        with tempfile.TemporaryDirectory() as tmp:
            status = Path(tmp, "status")
            status.write_text("Package: a\nVersion: 1\n\nPackage: b\n")
            n, manager = fetch.count_packages(
                pacman_local=os.path.join(tmp, "nope"),
                dpkg_status=str(status))
            self.assertEqual((n, manager), (2, "dpkg"))

    def test_collect_shape_and_configured_shell_terminal(self):
        info = fetch.collect(env={"SHELL": "/bin/bash"},
                             shell="/usr/bin/zsh", terminal="kitty")
        self.assertEqual(info["shell"], "zsh")
        self.assertEqual(info["terminal"], "kitty")
        for key in ("user", "host", "os", "kernel", "uptime",
                    "packages", "packageManager", "wm"):
            self.assertIn(key, info)
        self.assertTrue(info["kernel"])


if __name__ == "__main__":
    unittest.main()
