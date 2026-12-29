"""Primeira execucao de um convidado: nenhum padrao da maquina do autor.

Le os defaults direto do Config.qml (sem GUI): ingles, boas-vindas
pendente, desktop sem widgets, clima sem cidade fixa, tema preset que
nao depende de wallpaper/matugen, pasta de wallpapers generica.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")


class FirstRunDefaults(unittest.TestCase):
    def assertDefault(self, pattern):
        self.assertRegex(CONFIG, pattern)

    def test_language_english(self):
        self.assertDefault(r'property string language: "en"')

    def test_welcome_pending(self):
        self.assertDefault(r"property bool welcomeDone: false")

    def test_no_desktop_widgets(self):
        self.assertDefault(r"property var desktopWidgets: \[\]")

    def test_weather_no_fixed_city(self):
        self.assertDefault(r'property string weatherCity: ""')

    def test_theme_preset_without_wallpaper(self):
        self.assertDefault(r'property string themeSource: "preset"')

    def test_wallpaper_dir_generic(self):
        self.assertDefault(r'"/Pictures/Wallpapers"')
        self.assertNotIn("/Imagens/Wallpapers", CONFIG)

    def test_settings_json_not_in_tree(self):
        # Local ele existe (gitignored); versionado, nunca.
        if (ROOT / ".git").exists():
            import subprocess
            out = subprocess.run(["git", "ls-files"], cwd=ROOT,
                                 capture_output=True, text=True).stdout
            found = [l for l in out.splitlines() if l.endswith("settings.json")]
        else:
            found = [str(p) for p in ROOT.rglob("settings.json")]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
