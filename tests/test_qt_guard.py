import os
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "scripts"))
import qt_guard

WARN = ("WARN: Quickshell was built against Qt 6.12.0 but the "
        "system has updated to Qt 6.12.1 without rebuilding the "
        "package. This is likely to cause crashes")


class Result:
    def __init__(self, stdout="", stderr=""):
        self.stdout, self.stderr, self.returncode = stdout, stderr, 0


class TestQtGuard(unittest.TestCase):
    def test_parse_warn(self):
        self.assertEqual(qt_guard.parse_warn(WARN),
                         ("6.12.0", "6.12.1"))
        self.assertIsNone(qt_guard.parse_warn("tudo certo"))
        # ultimo aviso vence
        both = WARN + "\n" + WARN.replace("6.12.1", "6.12.2")
        self.assertEqual(qt_guard.parse_warn(both)[1], "6.12.2")

    def test_check_mismatch_from_qs(self):
        def run(cmd, **kw):
            if cmd[0] == "qs":
                return Result(stderr=WARN)
            return Result(stdout="6.12.1\n")
        with mock.patch.object(qt_guard.shutil, "which",
                               return_value="/usr/bin/x"):
            state = qt_guard.check(log="/nonexistent", run=run,
                                   which=lambda n: n == "yay")
        self.assertTrue(state["mismatch"])
        self.assertEqual(state["builtQt"], "6.12.0")
        self.assertEqual(state["systemQt"], "6.12.1")
        self.assertEqual(state["action"],
                         "yay -S --rebuild quickshell")

    def test_check_ok_sem_evidencia(self):
        def run(cmd, **kw):
            return Result(stdout="6.12.1\n")
        with mock.patch.object(qt_guard.shutil, "which",
                               return_value="/usr/bin/x"):
            state = qt_guard.check(log="/nonexistent", run=run)
        self.assertTrue(state["ok"])
        self.assertFalse(state["mismatch"])

    def test_log_warn(self):
        with tempfile.NamedTemporaryFile(
                "w", suffix=".log", delete=False) as f:
            f.write("INFO ok\n" + WARN + "\n")
            path = f.name
        try:
            self.assertEqual(qt_guard.log_warn(path),
                             ("6.12.0", "6.12.1"))
        finally:
            os.remove(path)

    def test_rebuild_action_por_gerenciador(self):
        self.assertIn("paru", qt_guard.rebuild_action(
            lambda n: n == "paru"))
        self.assertIn("dnf", qt_guard.rebuild_action(
            lambda n: n == "dnf"))
        self.assertIn("pacman", qt_guard.rebuild_action(
            lambda n: n == "pacman"))

    def test_notify_uma_vez_por_par(self):
        state = {"mismatch": True, "builtQt": "6.12.0",
                 "systemQt": "6.12.1",
                 "action": "yay -S --rebuild quickshell"}
        calls = []
        with tempfile.TemporaryDirectory() as tmp:
            notified = os.path.join(tmp, "notified")
            with mock.patch.object(qt_guard, "NOTIFIED", notified), \
                 mock.patch.object(qt_guard, "STATE_DIR", tmp), \
                 mock.patch.object(qt_guard.shutil, "which",
                                   return_value="/usr/bin/notify-send"):
                run = lambda cmd, **kw: calls.append(cmd) or Result()
                self.assertTrue(qt_guard.notify(state, run=run))
                self.assertFalse(qt_guard.notify(state, run=run))
                self.assertEqual(len(calls), 1)
                self.assertIn("6.12.0", calls[0][-1])
                # sarou: limpa a marca, proximo par avisa de novo
                qt_guard.notify({"mismatch": False}, run=run)
                self.assertFalse(os.path.exists(notified))

    def test_mensagens_oito_idiomas(self):
        self.assertEqual(
            set(qt_guard.MESSAGES),
            {"pt-BR", "en", "es", "fr", "de", "it", "ja", "zh"})
        for msg in qt_guard.MESSAGES.values():
            self.assertIn("{built}", msg)
            self.assertIn("{action}", msg)

    def test_watchdog_e_doctor_ligados(self):
        root = os.path.dirname(os.path.dirname(
            os.path.abspath(__file__)))
        watchdog = open(os.path.join(
            root, "scripts", "sirius-shell-watchdog.sh"),
            encoding="utf-8").read()
        self.assertIn("qt_guard.py", watchdog)
        self.assertIn("--notify", watchdog)
        doctor = open(os.path.join(root, "scripts", "doctor.py"),
                      encoding="utf-8").read()
        self.assertIn("qt_guard.check()", doctor)
        hook = open(os.path.join(
            root, "docs", "examples", "sirius-qt-guard.hook"),
            encoding="utf-8").read()
        self.assertIn("Target = qt6-base", hook)
        self.assertIn("PostTransaction", hook)


if __name__ == "__main__":
    unittest.main()
