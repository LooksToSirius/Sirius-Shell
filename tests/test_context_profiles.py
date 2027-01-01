"""Perfis de contexto: snapshot restaurado ao sair, troca mantem
o original, timer, IPC e chaves persistidas."""
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
def read(rel): return (ROOT / rel).read_text(encoding="utf-8")
class ContextProfiles(unittest.TestCase):
    def test_servico_e_ipc(self):
        s = read("services/ContextProfiles.qml")
        for frag in ["contextPrevious", "function activate", "function deactivate",
                     "offTimer", '"sirius-context"', "Wallpaper.set"]:
            self.assertIn(frag, s)
        self.assertIn("ContextProfiles", read("services/qmldir"))
    def test_config_e_ui(self):
        c = read("config/Config.qml")
        for k in ["contextProfiles", "contextActive", "contextPrevious"]:
            self.assertIn(f'"{k}"', c.split("knownKeys")[1])
        ui = read("modules/settings/SettingsContent.qml")
        catalog = read("services/SettingsCatalog.qml")
        self.assertIn('{ id: "perfis", cat: "sistema"', catalog)
        self.assertIn("ContextProfiles.toggle", ui)
if __name__ == "__main__":
    unittest.main()
