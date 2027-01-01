import importlib.util
import io
import json
import os
import pathlib
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAL = {
    "background": "#101418", "surface": "#1a2027",
    "surfaceVariant": "#3a4652", "primary": "#88d6bb",
    "onPrimary": "#00382b", "secondary": "#b2ccc1",
    "tertiary": "#a8cbe2", "text": "#dee4df",
    "textVariant": "#bfc9c3", "outline": "#89938e",
    "error": "#ffb4ab",
}


def load(name):
    spec = importlib.util.spec_from_file_location(
        "sirius_" + name.replace("-", "_"),
        ROOT / "scripts" / (name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class ThemeSyncWiring(unittest.TestCase):
    def test_um_processo_so_com_prioridade_baixa(self):
        theme = (ROOT / "theme/Theme.qml").read_text(encoding="utf-8")
        self.assertIn("scripts/theme-sync.py", theme)
        self.assertIn('"nice", "-n", "10"', theme)
        self.assertIn("lastSyncSignature", theme)
        # Nada dos quatro processos simultaneos de antes.
        for old in ("borderSync", "kittySync", "fastfetchSync",
                    "pywalfoxSync", '"apply-hypr"', '"apply-kitty"'):
            self.assertNotIn(old, theme)

    def test_wallpaper_fundo_primeiro_e_cache_matugen(self):
        sh = (ROOT / "scripts/wallpaper.sh").read_text(encoding="utf-8")
        self.assertLess(sh.index("current-wallpaper"),
                        sh.index('"$MATUGEN" image'))
        self.assertIn(".cache/sirius-shell/matugen", sh)
        self.assertNotIn("spicetify.py", sh)
        self.assertNotIn("pywalfox.py", sh)


class BorderLive(unittest.TestCase):
    def test_eval_sem_reload_com_paleta_da_shell(self):
        system = load("system")
        calls = []
        with mock.patch.object(system, "run",
                               lambda *a: calls.append(a)):
            ok = system.apply_border_live(
                {"sysBorderMode": "tema", "sysBorderSize": 2}, PAL)
        self.assertTrue(ok)
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][:2], ("hyprctl", "eval"))
        self.assertIn("rgba(88d6bbee)", calls[0][2])
        self.assertNotIn("reload", str(calls))

    def test_modo_sistema_nao_mexe(self):
        system = load("system")
        with mock.patch.object(system, "run") as run:
            self.assertFalse(system.apply_border_live(
                {"sysBorderMode": "sistema"}, PAL))
        run.assert_not_called()


class PywalfoxSemCli(unittest.TestCase):
    def test_sync_grava_modo_e_cores_sem_subprocess(self):
        mod = load("pywalfox")
        with tempfile.TemporaryDirectory() as td:
            mod.HOME = td
            mod.WAL_DIR = os.path.join(td, "wal")
            mod.WAL = os.path.join(mod.WAL_DIR, "colors.json")
            mod.CHROMIUM_THEME = os.path.join(td, "chromium-theme")
            with mock.patch.dict(os.environ,
                                 {"XDG_CONFIG_HOME": td}), \
                    mock.patch.object(mod, "_run") as cli, \
                    mock.patch.object(mod, "installed",
                                      lambda bid: False):
                mod.sync(c={"themeSource": "wallpaper",
                            "sysFirefoxDynamic": True,
                            "sysZenDynamic": True,
                            "sysChromiumDynamic": True}, pal=PAL)
            cli.assert_not_called()
            mode = json.load(open(os.path.join(
                td, "pywalfox", "config.json")))["theme_mode"]
            wal = json.load(open(mod.WAL))
            # Chromium nao instalado nao ganha tema gerado.
            self.assertFalse(os.path.exists(mod.CHROMIUM_THEME))
        self.assertEqual(mode, "dark")
        self.assertEqual(wal["special"]["cursor"], PAL["primary"])


class ThemeSyncSteps(unittest.TestCase):
    def test_passos_em_sequencia_com_paleta_do_payload(self):
        mod = load("theme-sync")
        seen = []

        class Fake:
            def __getattr__(self, name):
                def fn(*a, **k):
                    seen.append((name, a, k))
                return fn

        fake = Fake()
        fake.cfg = lambda: {
            "sysBorderMode": "tema", "sysTermTheme": "sirius",
            "sysFastfetchColor": "paleta",
            "sysFirefoxDynamic": True,
            "sysSpicetifyTheme": "sirius",
            "sysSpicetifyFollow": True}
        payload = json.dumps({"palette": PAL,
                              "config": {"surfaceTone": "cinza"}})
        with mock.patch.object(mod, "load", lambda name: fake), \
                mock.patch.object(mod.sys, "stdin",
                                  io.StringIO(payload)):
            self.assertEqual(mod.main(), 0)
        names = [n for n, _, _ in seen]
        self.assertEqual(names, ["apply_border_live", "apply_kitty",
                                 "apply_current", "sync", "sync"])
        for _, args, kwargs in seen:
            self.assertIn(PAL, list(args) + list(kwargs.values()))


if __name__ == "__main__":
    unittest.main()
