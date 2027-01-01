import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import hypr


class TestHypr(unittest.TestCase):
    def make_base(self, sigs):
        tmp = tempfile.TemporaryDirectory()
        base = Path(tmp.name)
        for sig, mtime in sigs.items():
            d = base / sig
            d.mkdir()
            sock = d / ".socket.sock"
            sock.touch()
            os.utime(sock, (mtime, mtime))
        self.addCleanup(tmp.cleanup)
        return str(base)

    def test_discovers_without_env(self):
        # O bug: shell sem HYPRLAND_INSTANCE_SIGNATURE.
        base = self.make_base({"sig-a": 100})
        self.assertEqual(hypr.find_signature({}, base), "sig-a")

    def test_newest_socket_wins_over_stale(self):
        base = self.make_base({"velha": 100, "nova": 200})
        self.assertEqual(hypr.find_signature({}, base), "nova")

    def test_env_signature_kept_if_alive(self):
        base = self.make_base({"velha": 100, "nova": 200})
        env = {"HYPRLAND_INSTANCE_SIGNATURE": "velha"}
        self.assertEqual(hypr.find_signature(env, base), "velha")

    def test_stale_env_signature_replaced(self):
        base = self.make_base({"nova": 200})
        env = {"HYPRLAND_INSTANCE_SIGNATURE": "morta"}
        self.assertEqual(hypr.find_signature(env, base), "nova")

    def test_no_hyprland(self):
        base = self.make_base({})
        self.assertIsNone(hypr.find_signature({}, base))

    def test_dispatch_injects_signature(self):
        base = self.make_base({"sig-a": 100})
        seen = {}

        def runner(cmd, env=None, capture_output=None, text=None):
            seen["cmd"] = cmd
            seen["env"] = env

            class R:
                returncode = 0
                stdout = "ok"
                stderr = ""
            return R()

        hypr.dispatch("hl.dsp.focus({ workspace = 3 })",
                      env={}, base=base, runner=runner)
        self.assertEqual(seen["cmd"][:2], ["hyprctl", "dispatch"])
        self.assertEqual(seen["env"]["HYPRLAND_INSTANCE_SIGNATURE"], "sig-a")


class TestFocusTop(unittest.TestCase):
    CLIENTS = [
        {"address": "0xaaa", "mapped": True, "hidden": False,
         "focusHistoryID": 2, "workspace": {"id": 1, "name": "1"}},
        {"address": "0xbbb", "mapped": True, "hidden": False,
         "focusHistoryID": 0, "workspace": {"id": 1, "name": "1"}},
        {"address": "0xccc", "mapped": True, "hidden": False,
         "focusHistoryID": 0,
         "workspace": {"id": -99, "name": "special:magic"}},
        {"address": "0xddd", "mapped": False, "hidden": False,
         "focusHistoryID": 0, "workspace": {"id": 1, "name": "1"}},
    ]

    def test_picks_last_used_on_active_workspace(self):
        self.assertEqual(
            hypr.pick_focus_target(self.CLIENTS, 1), "0xbbb")

    def test_special_only_when_open(self):
        only_special = [self.CLIENTS[2]]
        self.assertIsNone(hypr.pick_focus_target(only_special, 1))
        self.assertEqual(
            hypr.pick_focus_target(only_special, 1, "special:magic"),
            "0xccc")

    def test_no_candidates(self):
        self.assertIsNone(hypr.pick_focus_target([], 1))


if __name__ == "__main__":
    unittest.main()
