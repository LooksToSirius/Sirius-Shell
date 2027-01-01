"""Dock removida de vez (decisao do autor, 2027-01-01): sem
modulo, sem carga na shell, sem secao nas configuracoes, sem
passo no welcome, sem atalho/IPC. Chaves antigas no
settings.json sao ignoradas, nao quebram a carga. Se um dia
voltar, sera com desenho proprio."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class TestNoDock(unittest.TestCase):
    def test_module_gone_and_not_loaded(self):
        self.assertFalse((ROOT / "modules" / "dock").exists())
        self.assertFalse(
            (ROOT / "components" / "SiriusVuStrip.qml").exists())
        shell = read("shell.qml")
        self.assertNotIn("dock", shell.lower())

    def test_no_settings_section_or_welcome_step(self):
        settings = read("modules/settings/SettingsContent.qml")
        self.assertNotIn('sid: "dock"', settings)
        self.assertNotIn('{ id: "dock", cat:', settings)
        welcome = read("modules/welcome/Welcome.qml")
        self.assertNotIn("dock", welcome.lower())
        self.assertIn("stepCount: 7", welcome)

    def test_no_shortcut_ipc_or_config_surface(self):
        bar = read("modules/bar/Bar.qml")
        self.assertNotIn('name: "dock"', bar)
        self.assertNotIn("function dock()", bar)
        config = read("config/Config.qml")
        for dead in ("dockEnabled", "dockStyle", "dockOpt",
                     "dockFused", "migrateDockStyle"):
            self.assertNotIn(dead, config)
        keybinds = read("scripts/keybinds.py")
        self.assertNotIn('"dock"', keybinds)
        # Atalho antigo gravado nao ressuscita a acao removida.
        self.assertIn("if (defaultKeybinds[k] !== undefined)", config)

    def test_analyzer_and_bar_do_not_depend_on_dock(self):
        for rel in ("modules/analyzer/Analyzer.qml",
                    "modules/bar/Bar.qml",
                    "services/ContextProfiles.qml"):
            self.assertNotIn("dock", read(rel).lower(), rel)


if __name__ == "__main__":
    unittest.main()
