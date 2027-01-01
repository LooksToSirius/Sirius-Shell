"""Optional deps: consent, user-space first, never touch existing."""
import importlib.util
import os
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "optional_deps", os.path.join(ROOT, "scripts/optional-deps.py"))
od = importlib.util.module_from_spec(spec)
spec.loader.exec_module(od)


class Catalog(unittest.TestCase):
    def test_spicetify_and_pywalfox_are_user_space(self):
        self.assertEqual(od.CATALOG["spicetify"][1], "user")
        self.assertEqual(od.CATALOG["pywalfox"][1], "user")

    def test_every_optional_has_feature(self):
        for cmd, (feat, kind, pkgs) in od.CATALOG.items():
            self.assertTrue(feat, cmd)
            self.assertIn(kind, ("user", "system"), cmd)
            if kind == "system":
                self.assertTrue(pkgs, cmd)

    def test_system_command_only_missing(self):
        with mock.patch.object(od, "present", lambda c: c != "zenity"), \
                mock.patch.object(od, "manager", lambda: "pacman"):
            self.assertEqual(od.system_command(),
                             "sudo pacman -S --needed zenity")

    def test_system_command_empty_when_nothing_missing(self):
        with mock.patch.object(od, "present", lambda c: True):
            self.assertEqual(od.system_command(), "")

    def test_existing_spicetify_untouched(self):
        with mock.patch.object(od, "present", lambda c: True), \
                mock.patch.object(od.urllib.request, "urlopen") as net:
            self.assertIn("untouched", od.install_spicetify())
            net.assert_not_called()

    def test_existing_pywalfox_untouched(self):
        with mock.patch.object(od, "present", lambda c: True):
            self.assertIn("untouched", od.install_pywalfox())

    def test_installer_asks_and_has_flags(self):
        src = open(os.path.join(ROOT, "install.sh")).read()
        for needle in ("--with-optional", "--no-optional",
                       "optional-deps.py", "[y/N]"):
            self.assertIn(needle, src)


if __name__ == "__main__":
    unittest.main()
