"""Previa de temas nas configuracoes: componente, modos e hover."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class TestThemePreview(unittest.TestCase):
    def test_componente_e_qmldir(self):
        self.assertTrue((ROOT / "components/ThemePreview.qml").exists())
        self.assertIn("ThemePreview 1.0 ThemePreview.qml",
                      read("components/qmldir"))

    def test_modos(self):
        src = read("components/ThemePreview.qml")
        for mode in ("shell", "bar", "panel", "desktop", "analyzer",
                     "apps", "spotify"):
            self.assertIn(f'root.mode === "{mode}"', src)

    def test_previa_nao_grava_config(self):
        src = read("components/ThemePreview.qml")
        self.assertNotIn("Config.set(", src)
        self.assertNotIn("Config.sysSet(", src)

    def test_hover_antes_de_aplicar(self):
        chip = read("components/SiriusChip.qml")
        row = read("components/SiriusChoiceRow.qml")
        settings = read("modules/settings/SettingsContent.qml")
        self.assertIn("signal hovered(bool on)", chip)
        self.assertIn("signal hovered(string id)", row)
        for state in ("previewPreset", "previewBarStyle",
                      "previewMaterial", "previewDesktopStyle",
                      "previewFont", "previewGtk", "previewIcons",
                      "previewCursor", "previewAnalyzerStyle",
                      "previewSpotifyStyle"):
            self.assertIn(state, settings)

    def test_secoes_com_previa(self):
        settings = read("modules/settings/SettingsContent.qml")
        for mode in ("shell", "bar", "panel", "desktop", "analyzer",
                     "apps", "spotify"):
            self.assertIn(f'ThemePreview {{ mode: "{mode}"', settings)

    def test_string_nova_traduzida(self):
        i18n = read("config/I18n.qml")
        key = "Passe o mouse pra ver antes de aplicar; clique pra valer."
        self.assertEqual(i18n.count(f'"{key}":'), 7)


if __name__ == "__main__":
    unittest.main()
