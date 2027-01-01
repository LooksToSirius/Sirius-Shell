"""P1 1-4: coletores do painel ligados por aba, keybinds.py apply
em instalacao nova, atalhos do player editaveis em Settings e IPC
sirius-analyzer toggle/show/hide que o README promete."""
import contextlib
import importlib.util
import io
import json
import re
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


def load_keybinds():
    spec = importlib.util.spec_from_file_location(
        "keybinds_p1a", ROOT / "scripts" / "keybinds.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class PanelCollectors(unittest.TestCase):
    def test_refresh_liga_cada_coletor_na_sua_aba(self):
        panel = read("modules/panel/Panel.qml")
        m = re.search(r"function refresh\(\) \{(.*?)\n    \}\n    onTabChanged",
                      panel, re.S)
        self.assertIsNotNone(m, "refresh() nao encontrado")
        body = m.group(1)
        # painel fechado nao coleta
        self.assertIn("if (!open) return", body)
        for tab, proc in [
                ("audio", "audioDevProc"), ("network", "netDetailsProc"),
                ("network", "netSavedProc"), ("weather", "weatherFcProc"),
                ("battery", "batDetailsProc"), ("privacy", "privacyProc"),
                ("calendar", "remindersProc"), ("clipboard", "clipProc")]:
            self.assertRegex(
                body,
                r'tab === "%s"[^}]*%s\.running = true' % (tab, proc),
                "%s nao liga na aba %s" % (proc, tab))
        # previsao sem cidade nao consulta (geolocalizaria por IP)
        self.assertRegex(body, r'tab === "weather" && '
                         r'Config\.weatherCity\.trim\(\) !== ""\)\s*\n\s*'
                         r'weatherFcProc\.running = true')


class KeybindsFreshInstall(unittest.TestCase):
    def test_apply_sem_diretorio_nem_keybinds_lua(self):
        mod = load_keybinds()
        with tempfile.TemporaryDirectory() as tmp:
            hypr = Path(tmp) / "config" / "hypr"
            mod.HYPR_DIR = str(hypr)
            mod.KEYBINDS = str(hypr / "keybinds.lua")
            mod.MANAGED = str(hypr / "sirius-keybinds.lua")
            mod.BACKUP = str(Path(tmp) / "backup")
            mod.SETTINGS = str(Path(tmp) / "settings.json")

            def no_hyprctl(*args):
                raise FileNotFoundError("hyprctl")
            mod.run_hypr = no_hyprctl

            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = mod.apply()
            self.assertEqual(rc, 0)
            st = json.loads(out.getvalue())
            self.assertTrue((hypr / "keybinds.lua").exists())
            self.assertTrue((hypr / "sirius-keybinds.lua").exists())
            self.assertIn('require("sirius-keybinds")',
                          (hypr / "keybinds.lua").read_text())
            self.assertIn("sirius:playPause",
                          (hypr / "sirius-keybinds.lua").read_text())
            # status honesto: o que criou, sem fingir reload, e sem
            # hyprland.lua nao da pra afirmar que o require e lido
            self.assertIn(str(hypr), st["created"])
            self.assertIn(str(hypr / "keybinds.lua"), st["created"])
            self.assertIn("não recarregado", st["reload"])
            self.assertIsNone(st["keybindsRequired"])
            self.assertTrue(st["keybindsExists"])
            # segunda vez: nada criado, require nao duplica
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                self.assertEqual(mod.apply(), 0)
            st = json.loads(out.getvalue())
            self.assertEqual(st["created"], [])
            self.assertEqual(
                (hypr / "keybinds.lua").read_text().count(
                    'require("sirius-keybinds")'), 1)


class SettingsPlayerBinds(unittest.TestCase):
    def test_settings_tem_as_22_binds_do_keybinds_py(self):
        mod = load_keybinds()
        settings = read("modules/settings/SettingsContent.qml")
        m = re.search(r"readonly property var keybindActions: \[(.*?)\]\n",
                      settings, re.S)
        self.assertIsNotNone(m)
        ids = re.findall(r'\{id:"(\w+)"', m.group(1))
        self.assertEqual(ids, [a[0] for a in mod.ACTIONS])
        for action in ("player", "playPause", "nextTrack", "prevTrack"):
            self.assertIn(action, ids)
        # capturar pressionando a tecla de midia gera o combo XF86
        for key, combo in [("Key_MediaPlay", "XF86AUDIOPLAY"),
                           ("Key_MediaNext", "XF86AUDIONEXT"),
                           ("Key_MediaPrevious", "XF86AUDIOPREV")]:
            self.assertIn('special[Qt.%s] = "%s"' % (key, combo), settings)
        # restaurar padrao cobre as 21 (antes so 10)
        for action, _title, combo in mod.ACTIONS:
            self.assertIn('%s:"%s"' % (action, combo), settings)

    def test_strings_novas_nos_7_dicionarios(self):
        text = read("config/I18n.qml")
        decoder = json.JSONDecoder()
        for lang in ("en", "es", "fr", "de", "it", "ja", "zh"):
            marker = '"%s": {' % lang
            i = text.index(marker) + len(marker) - 1
            obj, _ = decoder.raw_decode(text[i:])
            for key in ("Abre o player expandido",
                        "Toca ou pausa a faixa atual",
                        "Avança para a próxima faixa",
                        "Volta para a faixa anterior",
                        "Tocar/pausar", "Próxima faixa", "Faixa anterior"):
                self.assertIn(key, obj, "%s sem %r" % (lang, key))
                self.assertTrue(obj[key].strip())


class AnalyzerIpc(unittest.TestCase):
    def test_toggle_show_hide_existem_e_readme_confere(self):
        analyzer = read("modules/analyzer/Analyzer.qml")
        m = re.search(r'IpcHandler \{ target: "sirius-analyzer"(.*?)\n    \}',
                      analyzer, re.S)
        self.assertIsNotNone(m)
        handler = m.group(1)
        for fn in ("toggle", "show", "hide", "status",
                   "resetStats", "resetLufs"):
            self.assertIn("function %s()" % fn, handler)
        self.assertIn('Config.set("analyzerEnabled", !Config.analyzerEnabled)',
                      handler)
        self.assertIn('Config.set("analyzerEnabled", true)', handler)
        self.assertIn('Config.set("analyzerEnabled", false)', handler)
        readme = read("README.md")
        self.assertIn("`sirius-analyzer`: toggle, show, hide", readme)


if __name__ == "__main__":
    unittest.main()
