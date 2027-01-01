"""Updates: notice and button, never self-updating."""
import importlib.util
import os
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "sirius_update", os.path.join(ROOT, "scripts/update.py"))
up = importlib.util.module_from_spec(spec)
spec.loader.exec_module(up)


class Update(unittest.TestCase):
    def test_parse(self):
        self.assertGreater(up.parse("v1.2.0"), up.parse("1.1.9"))
        self.assertEqual(up.parse("1.0"), (1, 0, 0))

    def test_version_file_exists(self):
        self.assertTrue(os.path.isfile(os.path.join(ROOT, "VERSION")))
        self.assertNotEqual(up.local_version(), "0.0.0")

    def test_check_throttled_and_notifies_once(self):
        state = {}
        with mock.patch.object(up, "load_state", lambda: state), \
                mock.patch.object(up, "save_state",
                                  lambda s: state.update(s)), \
                mock.patch.object(up, "latest",
                                  return_value=("9.9.9", "url")), \
                mock.patch.object(up.shutil, "which",
                                  return_value="/usr/bin/notify-send"), \
                mock.patch.object(up.subprocess, "run") as run:
            r1 = up.check(notify=True)
            r2 = up.check(notify=True)
            self.assertTrue(r1["available"])
            self.assertTrue(r2["cached"])
            self.assertEqual(run.call_count, 1)

    def test_apply_noop_when_current(self):
        with mock.patch.object(up, "latest",
                               return_value=(up.local_version(), "url")):
            r = up.apply()
            self.assertTrue(r["ok"])
            self.assertFalse(r["updated"])

    def test_settings_has_update_button(self):
        src = open(os.path.join(
            ROOT, "modules/settings/SettingsContent.qml")).read()
        self.assertIn("update.py", src)
        self.assertIn("Atualizar agora", src)

    def test_startup_only_checks(self):
        src = open(os.path.join(ROOT, "shell.qml")).read()
        self.assertIn("check", src)
        self.assertNotIn("update.py\", \"apply", src)


if __name__ == "__main__":
    unittest.main()
