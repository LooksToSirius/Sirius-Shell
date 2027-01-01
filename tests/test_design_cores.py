import pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parent.parent
def read(p): return (ROOT/p).read_text()
class DesignCores(unittest.TestCase):
    def test_panel_is_tinted_gray_not_deep_black(self):
        t = read("theme/Theme.qml")
        self.assertIn("function elevate", t)
        self.assertIn("elevate(background, 0.045", t)
        self.assertNotIn("Qt.rgba(3/255, 3/255, 8/255, Config.panelOpacity)", t)
    def test_module_opens_compact_anchored_surface(self):
        p = read("modules/panel/Panel.qml"); b = read("modules/bar/Bar.qml")
        self.assertIn("function toggleModule", p)
        self.assertIn("compact ? Design.widthCompact", p)
        self.assertIn("compactWidth: 540", read("config/Config.qml"))
        self.assertIn("triggerX - menuW / 2", p)
        self.assertIn("visible: !root.compact", p)
        self.assertIn("panel.toggleModule(name)", b)
        self.assertIn('const moduleTabs = ["media","audio","system","network"', b)
    def test_full_menu_still_exists(self):
        p = read("modules/panel/Panel.qml")
        self.assertIn("root.compact = false", p)
        self.assertIn("widthPanelHome", p)
if __name__ == "__main__": unittest.main()
