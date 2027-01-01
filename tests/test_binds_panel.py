"""Atalhos (Super+H): lista unica em Configuracoes > Atalhos.

A acao `binds` continua existindo em todos os lugares (Config,
keybinds.py, Settings, GlobalShortcut, IPC sirius-binds), mas nao
ha mais painel separado: Super+H abre a secao Atalhos com busca
unica filtrando Sirius editaveis, Hyprland fixos e internos fixos.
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
        self.assertIn("withKeybindDefaults(c.keybinds)", config)

    def test_settings_super_virgula_padrao(self):
        # Super+virgula (estilo macOS) abre Configuracoes: o padrao
        # tem que ser o mesmo nos tres lugares que o declaram.
        spec = importlib.util.spec_from_file_location(
            "keybinds", ROOT / "scripts" / "keybinds.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        self.assertIn(("settings", "Configurações", "SUPER+COMMA"),
                      mod.ACTIONS)
        self.assertIn("settings: \"SUPER+COMMA\"",
                      read("config/Config.qml"))
        self.assertIn("settings:\"SUPER+COMMA\"",
                      read("modules/settings/SettingsContent.qml"))

    def test_settings_atalhos_editavel(self):
        settings = read("modules/settings/SettingsContent.qml")
        self.assertIn('{id:"binds",title:I18n.tr("Painel de atalhos")', settings)
        self.assertIn('binds:"SUPER+H"', settings)  # restaurar padrao

    def test_bar_shortcut_openonly_ipc_sem_painel_separado(self):
        bar = read("modules/bar/Bar.qml")
        self.assertNotIn('import "../binds"', bar)
        self.assertNotIn("BindsPanel", bar)
        self.assertFalse((ROOT / "modules" / "binds").exists())
        self.assertIn('name: "binds"', bar)  # GlobalShortcut sirius:binds
        self.assertIn('case "binds": panel.toggle("atalhos"); break', bar)
        self.assertIn('target: "sirius-binds"', bar)
        for fn in ("toggle", "open", "close"):
            self.assertIn("function %s()" % fn, bar)

    def test_lista_unica_tres_grupos_busca(self):
        settings = read("modules/settings/SettingsContent.qml")
        for section in ("SIRIUS — EDITÁVEIS", "HYPRLAND — FIXOS",
                        "INTERNOS DA SIRIUS — FIXOS"):
            self.assertIn(section, settings)
        self.assertIn("filteredKeybindActions", settings)
        self.assertIn("filteredHyprBinds", settings)
        self.assertIn("filteredInternalBinds", settings)
        self.assertIn('combo: "SPACE"', settings)  # player
        self.assertIn("SiriusSearchField", settings)

    def test_painel_le_binds_atuais_nao_padrao(self):
        # Super+H mostra o bind que o usuario configurou: combo
        # editavel ligado em Config.keybinds e status relido a
        # cada mudanca de Config (captura, IPC ou settings.json
        # editado por fora) e ao entrar na secao pela sidebar.
        settings = read("modules/settings/SettingsContent.qml")
        self.assertIn("combo: (Config.keybinds || {})[modelData.id]",
                      settings)
        self.assertIn("function onKeybindsChanged()", settings)
        self.assertIn("function onKeybindOverridesChanged()", settings)
        self.assertIn("root.refreshKeybinds()", settings)
        self.assertIn('root.section === "atalhos"', settings)
        # Caminho do keybinds.lua vem do status, nao fixo da
        # maquina do autor.
        self.assertIn("root.keybindStatus.keybindsFile", settings)

    def test_status_reflete_settings_atual(self):
        # A fonte do painel (keybinds.py status) devolve o combo
        # gravado nas configuracoes, nao o padrao de fabrica.
        import tempfile
        spec = importlib.util.spec_from_file_location(
            "keybinds", ROOT / "scripts" / "keybinds.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        with tempfile.TemporaryDirectory() as d:
            cfg = Path(d) / "settings.json"
            cfg.write_text(json.dumps({"keybinds": {
                "settings": "SUPER+PERIOD",
                "binds": "SUPER+SHIFT+H"}}), encoding="utf-8")
            mod.SETTINGS = str(cfg)
            mod.KEYBINDS = str(Path(d) / "keybinds.lua")
            shell = {b["id"]: b for b in mod.status()["shell"]}
        self.assertEqual(shell["settings"]["combo"], "SUPER+PERIOD")
        self.assertEqual(shell["settings"]["default"], "SUPER+COMMA")
        self.assertEqual(shell["binds"]["combo"], "SUPER+SHIFT+H")
        self.assertEqual(shell["binds"]["default"], "SUPER+H")

    def test_strings_novas_nos_7_dicionarios(self):
        text = read("config/I18n.qml")
        decoder = json.JSONDecoder()
        for lang in ("en", "es", "fr", "de", "it", "ja", "zh"):
            marker = '"%s": {' % lang
            i = text.index(marker) + len(marker) - 1
            obj, _ = decoder.raw_decode(text[i:])
            for key in ("Painel de atalhos", "SIRIUS — EDITÁVEIS",
                        "HYPRLAND — FIXOS", "INTERNOS DA SIRIUS — FIXOS",
                        "Abre Configurações em Atalhos"):
                self.assertIn(key, obj, "%s sem %r" % (lang, key))


if __name__ == "__main__":
    unittest.main()
