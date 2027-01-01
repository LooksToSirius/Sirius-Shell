"""Painel de atalhos (Super+H): a acao `binds` precisa existir em
todos os lugares ao mesmo tempo — Config.keybinds (editavel),
scripts/keybinds.py ACTIONS (gera o bind do Hyprland), Settings
Atalhos (captura/substituir), GlobalShortcut + openOnly/closeOthers
na Bar, IPC sirius-binds e o modulo modules/binds. Faltar um deles
e o Super+H morto ou o painel fora do um-painel-por-vez.
"""
import importlib.util
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class BindsAction(unittest.TestCase):
    def test_keybinds_py_tem_binds_super_h(self):
        spec = importlib.util.spec_from_file_location(
            "keybinds", ROOT / "scripts" / "keybinds.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        self.assertIn(("binds", "Painel de atalhos", "SUPER+H"), mod.ACTIONS)
        shell = {b["id"]: b for b in mod.status()["shell"]}
        self.assertEqual(shell["binds"]["combo"], "SUPER+H")
        self.assertEqual(shell["binds"]["default"], "SUPER+H")

    def test_config_default_e_merge_de_settings_antigo(self):
        config = read("config/Config.qml")
        self.assertIn('binds: "SUPER+H"', config)
        # settings.json sem a chave nova nasce com o padrao
        self.assertIn("withKeybindDefaults(c.keybinds)", config)

    def test_settings_atalhos_editavel(self):
        settings = read("modules/settings/SettingsContent.qml")
        self.assertIn('{id:"binds",title:I18n.tr("Painel de atalhos")', settings)
        self.assertIn('binds:"SUPER+H"', settings)  # restaurar padrao

    def test_bar_shortcut_openonly_ipc(self):
        bar = read("modules/bar/Bar.qml")
        self.assertIn('import "../binds"', bar)
        self.assertIn("BindsPanel { id: bindsPanel }", bar)
        self.assertIn('name: "binds"', bar)  # GlobalShortcut sirius:binds
        self.assertIn('case "binds": bindsPanel.toggle(); break', bar)
        self.assertIn('if (except !== "binds") bindsPanel.open = false', bar)
        self.assertIn('target: "sirius-binds"', bar)
        for fn in ("toggle", "open", "close"):
            self.assertIn("function %s()" % fn, bar)

    def test_painel_tres_secoes_busca_e_fechamento(self):
        panel = read("modules/binds/BindsPanel.qml")
        self.assertIn('"sirius:binds"', panel)
        self.assertIn('"siriusnoblur:binds"', panel)
        self.assertIn('sequence: "Escape"', panel)
        self.assertIn("SiriusSearchField", panel)
        self.assertIn("scripts/keybinds.py", panel)  # status shell+hypr
        self.assertIn("Config.keybinds", panel)
        for section in ("SIRIUS — EDITÁVEIS", "HYPRLAND — FIXOS",
                        "INTERNOS DA SIRIUS — FIXOS"):
            self.assertIn(section, panel)
        self.assertIn('combo: "SPACE"', panel)  # player
        qmldir = read("modules/binds/qmldir")
        self.assertIn("BindsPanel 1.0 BindsPanel.qml", qmldir)

    def test_strings_novas_nos_7_dicionarios(self):
        text = read("config/I18n.qml")
        decoder = json.JSONDecoder()
        for lang in ("en", "es", "fr", "de", "it", "ja", "zh"):
            marker = '"%s": {' % lang
            i = text.index(marker) + len(marker) - 1
            obj, _ = decoder.raw_decode(text[i:])
            for key in ("Painel de atalhos", "SIRIUS — EDITÁVEIS",
                        "HYPRLAND — FIXOS", "INTERNOS DA SIRIUS — FIXOS",
                        "Conflito — não aplicado", "Esc fecha"):
                self.assertIn(key, obj, "%s sem %r" % (lang, key))


if __name__ == "__main__":
    unittest.main()
