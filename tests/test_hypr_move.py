"""Mover janela entre workspaces (overview manipulavel).

NAO executado nesta frente pela trava de risco de execucao;
rodar com aprovacao explicita do usuario.
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import hypr  # noqa: E402

CLIENTS = [
    {"address": "0xaaa", "title": "Firefox", "class": "firefox",
     "workspace": {"id": 1}},
    {"address": "0xbbb", "title": "Kitty", "class": "kitty",
     "workspace": {"id": 2}},
    {"address": "0xccc", "title": "Kitty", "class": "kitty",
     "workspace": {"id": 3}},
]


class TestMoveWindow(unittest.TestCase):
    def test_expr_is_lua_without_follow(self):
        expr = hypr.move_expr(4, "0xaaa")
        self.assertIn("hl.dsp.window.move", expr)
        self.assertIn('workspace = "4"', expr)
        self.assertIn("follow = false", expr)
        self.assertIn('window = "address:0xaaa"', expr)

    def test_resolve_exact_unique_ambiguous(self):
        self.assertEqual(hypr.resolve_address(CLIENTS, "0xbbb"), "0xbbb")
        self.assertEqual(hypr.resolve_address(CLIENTS, "Firefox"), "0xaaa")
        self.assertIsNone(hypr.resolve_address(CLIENTS, "Kitty"))
        self.assertIsNone(hypr.resolve_address(CLIENTS, "0xzzz"))

    def test_move_verifies_after_dispatch(self):
        state = {"ws": 1}
        calls = []

        def runner(cmd, env=None, capture_output=None, text=None):
            calls.append(cmd)

            class R:
                returncode = 0
                stdout = "ok"
                stderr = ""
            if cmd[:2] == ["hyprctl", "clients"]:
                import json
                R.stdout = json.dumps([{
                    "address": "0xaaa", "title": "Firefox",
                    "class": "firefox",
                    "workspace": {"id": state["ws"]}}])
            else:
                state["ws"] = 4
            return R()

        self.assertEqual(
            hypr.move_window(4, "0xaaa", env={}, base="/nonexistent",
                             runner=runner), 0)
        self.assertEqual(hypr.move_window(99, "0xaaa"), 2)


if __name__ == "__main__":
    unittest.main()
