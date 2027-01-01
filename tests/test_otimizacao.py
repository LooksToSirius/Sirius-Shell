import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


def read(p):
    return (ROOT / p).read_text(encoding="utf-8")


class OtimizacaoTest(unittest.TestCase):
    def test_spotify_live_reload_probes_before_swapping(self):
        js = read("assets/spicetify/Sirius/theme.js")
        # Sonda media=print nao aplica na tela; troca so se mudou.
        self.assertIn("probe.media = \"print\"", js)
        self.assertIn("sheetHash", js)
        self.assertIn("h === seen[name]", js)

    def test_locks_exits_when_orphaned_and_caches_leds(self):
        src = read("scripts/locks.py")
        self.assertIn("os.getppid() != parent", src)
        self.assertIn("cached_files", src)
        self.assertIn("POLL = 0.4", src)

    def test_non_glass_surfaces_stay_out_of_blur_rule(self):
        self.assertIn("siriusnoblur:background",
                      read("modules/background/Background.qml"))
        cap = read("modules/capture/Capture.qml")
        self.assertIn("siriusnoblur:capture\"", cap)
        self.assertIn("siriusnoblur:capture-flash", cap)
        self.assertIn("desktopWidgets.length > 0",
                      read("modules/desktop/Desktop.qml"))
        self.assertIn("Config.barBlurActive",
                      read("modules/analyzer/Analyzer.qml"))

    def test_shader_renders_below_full_resolution(self):
        src = read("modules/background/AnimatedWallpaper.qml")
        self.assertIn("layer.textureSize", src)
        self.assertIn("root.width * 0.7", src)
        self.assertIn("covering", src)
        self.assertIn("visible: !animated.covering",
                      read("modules/background/Background.qml"))

    def test_analyzer_canvas_rasterizes_on_gpu(self):
        self.assertIn("Canvas.FramebufferObject",
                      read("components/AnalyzerCanvas.qml"))


if __name__ == "__main__":
    unittest.main()
