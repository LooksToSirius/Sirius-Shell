import os, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f: return f.read()

class AnalyzerBackground(unittest.TestCase):
    def test_bar_capsule_does_not_paint_behind_analyzer(self):
        # A capsula da barra atras da janela do analisador pintava
        # capsuleColor sempre: transparente/opacidade nao mudavam nada.
        bar = read("modules/bar/Bar.qml")
        i = bar.index("objectName: \"analyzer\"")
        self.assertIn("bgOverride: \"transparent\"", bar[i:i+600])
        cap = read("components/Capsule.qml")
        self.assertIn("property var bgOverride: null", cap)
        self.assertIn("bgOverride !== null ? bgOverride", cap)
    def test_tema_is_palette_surface_not_capsule_black(self):
        # capsuleColor no tema wallpaper e o mesmo #030308 do preto.
        an = read("modules/analyzer/Analyzer.qml")
        self.assertIn("effectiveBackground === \"tema\" ? Theme.surface", an)
        self.assertNotIn("Theme.capsuleColor", an)
        ps = read("modules/player/PlayerStage.qml")
        self.assertIn("String(Theme.surface)", ps)
    def test_transparente_and_opacity_reach_center_and_modules(self):
        an = read("modules/analyzer/Analyzer.qml")
        self.assertEqual(an.count("effectiveBackground === \"transparente\" ? \"transparent\""), 2)
        self.assertEqual(an.count("opacity: Config.analyzerBgOpacity / 100"), 2)
if __name__ == "__main__":
    unittest.main()
