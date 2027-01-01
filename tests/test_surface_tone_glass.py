import pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parent.parent
def read(p): return (ROOT/p).read_text(encoding="utf-8")
class SurfaceToneGlass(unittest.TestCase):
    def test_conservative_defaults(self):
        # Padrao que roda bem em maquina fraca: cinza tingido,
        # vidro desligado, menus opacos. Teto alto e opt-in.
        c = read("config/Config.qml")
        self.assertIn('property string surfaceTone: "cinza"', c)
        self.assertIn("property bool panelGlass: false", c)
        self.assertIn('"surfaceTone","panelGlass"', c)  # persiste
    def test_deep_black_is_opt_in_and_keeps_hierarchy(self):
        t = read("theme/Theme.qml"); d = read("theme/Design.qml")
        self.assertIn('Config.surfaceTone === "preto-profundo"', t)
        self.assertIn("deepBlack", t)
        self.assertIn("elevate(background, 0.045", t)  # cinza segue padrao
        self.assertIn("Theme.deepBlack ? 1.4 : 1", d)  # veu reforca degraus
    def test_analyzer_background_follows_surface_tone(self):
        t = read("theme/Theme.qml"); a = read("modules/analyzer/Analyzer.qml")
        p = read("modules/player/PlayerStage.qml")
        self.assertIn("analyzerBase", t)
        self.assertEqual(a.count(": Theme.analyzerBase"), 2)
        self.assertIn("String(Theme.analyzerBase)", p)
        # escolha dele nao muda: preto/tema/transparente continuam
        s = read("modules/settings/SettingsContent.qml")
        self.assertIn('id:"preto"', s); self.assertIn('id:"transparente"', s)
    def test_glass_caps_opacity_and_forces_blur_namespace(self):
        c = read("config/Config.qml"); p = read("modules/panel/Panel.qml")
        self.assertIn("Math.min(panelOpacity, 0.72)", c)
        self.assertIn("(panelBlur || panelMaterialGlass)", c)
        self.assertIn("Config.panelBlurActive ?", p)
    def test_settings_rows_and_i18n(self):
        s = read("modules/settings/SettingsContent.qml"); i = read("config/I18n.qml")
        for key in ["Tom das superfícies", "Cinza tingido",
                    "Preto profundo", "Material dos menus", "Vidro fosco"]:
            self.assertIn(f'I18n.tr("{key}")', s)
            self.assertEqual(i.count(f'"{key}":'), 7, key)
if __name__ == "__main__": unittest.main()
