"""Dashboard Classico (antiga tela inicial, layout da foto).

Opt-in, reversivel, gated. Usuario novo nasce sem
(dashboardPreset "", desktopWidgets []); homeEnabled e alias
somente-leitura do dono unico de preset;
ligar guarda o layout anterior e aplica relogio gigante/
sistema/fetch a esquerda, cmatrix/player a direita e espectro
embaixo no centro; desligar restaura o anterior guardado.
"""
import math
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")
DESKTOP = (ROOT / "modules" / "desktop" / "Desktop.qml").read_text(
    encoding="utf-8")
WIDGET = (ROOT / "modules" / "desktop" / "DesktopWidget.qml").read_text(
    encoding="utf-8")
SETTINGS = (ROOT / "modules" / "settings" / "SettingsContent.qml"
            ).read_text(encoding="utf-8")

def known_keys():
    """Segmento knownKeys do Config (chaves persistidas)."""
    return CONFIG.split("knownKeys:",1)[1].split("]",1)[0]



def home_layout(cols, rows):
    """Espelho da formula de Config.homeLayoutFor (grade do Desktop)."""
    cols = max(4, round(cols) or 13)
    rows = max(3, round(rows) or 8)
    left_w = min(cols - 2, max(2, round(cols * 5 / 13)))
    right_w = max(2, min(cols - left_w, round(cols * 4 / 13)))
    right_col = cols - right_w
    block_h = max(1, math.floor((rows - 2) / 3))
    analyzer_h = max(1, min(2, rows - block_h * 3))
    cmatrix_h = min(rows - block_h, block_h + 1)
    return [
        ("clock", 0, 0, left_w, block_h),
        ("system", 0, block_h, left_w, block_h),
        ("fetch", 0, block_h * 2, left_w, block_h),
        ("cmatrix", right_col, 0, right_w, cmatrix_h),
        ("media", right_col, cmatrix_h, right_w, block_h),
        ("analyzer", round((cols - left_w) / 2), rows - analyzer_h,
         left_w, analyzer_h),
    ]


class HomeDefaults(unittest.TestCase):
    def test_new_user_without_home(self):
        self.assertRegex(CONFIG, r'property string dashboardPreset: ""')
        self.assertRegex(CONFIG, r"property var desktopWidgets: \[\]")
        self.assertRegex(CONFIG, r"property var dashboardLayout: \[\]")
        self.assertRegex(
            CONFIG, r"property var dashboardPreviousLayout: null")
        self.assertIn(
            'readonly property bool homeEnabled: '
            'dashboardPreset === "classico"', CONFIG)

    def test_keys_persist(self):
        for key in ("dashboardPreset", "dashboardLayout",
                    "dashboardPreviousLayout",
                    "dashboardPreviousDesktopEnabled"):
            self.assertIn(f'"{key}"', known_keys())
        # Alias nao persiste: chave legada so vive na migracao.
        self.assertNotIn('"homeEnabled"', known_keys())


class HomeLayoutGeometry(unittest.TestCase):
    def test_reference_1920x1080_grid(self):
        layout = {t: (c, r, w, h) for t, c, r, w, h in home_layout(13, 8)}
        self.assertEqual(layout["clock"], (0, 0, 5, 2))
        self.assertEqual(layout["system"], (0, 2, 5, 2))
        self.assertEqual(layout["fetch"], (0, 4, 5, 2))
        self.assertEqual(layout["cmatrix"], (9, 0, 4, 3))
        self.assertEqual(layout["media"], (9, 3, 4, 2))
        self.assertEqual(layout["analyzer"], (4, 6, 5, 2))

    def test_no_overlap_real_grids(self):
        for cols, rows in ((13, 8), (9, 5), (16, 9), (11, 6)):
            cells = {}
            for type_, col, row, w, h in home_layout(cols, rows):
                self.assertGreaterEqual(col, 0, type_)
                self.assertGreaterEqual(row, 0, type_)
                self.assertLessEqual(col + w, cols, type_)
                self.assertLessEqual(row + h, rows, type_)
                for x in range(col, col + w):
                    for y in range(row, row + h):
                        self.assertNotIn((x, y), cells,
                                         f"{type_} sobrepoe em {cols}x{rows}")
                        cells[(x, y)] = type_


class HomeWiring(unittest.TestCase):
    def test_toggle_saves_and_restores_previous(self):
        self.assertIn(
            'set("dashboardPreviousLayout", cloneValue(desktopWidgets))',
            CONFIG)
        self.assertIn("cloneValue(dashboardPreviousLayout)", CONFIG)
        self.assertIn('set("dashboardLayout", layout)', CONFIG)
        for uid in ("home-clock", "home-system", "home-fetch",
                    "home-cmatrix", "home-media", "home-analyzer"):
            self.assertIn(uid, CONFIG)

    def test_settings_toggle_and_ipc_with_real_grid(self):
        self.assertIn('I18n.tr("Dashboard Clássico")', SETTINGS)
        self.assertIn("on: Config.dashClassicoEnabled", SETTINGS)
        self.assertIn('"sirius-desktop","classico"', SETTINGS)
        self.assertIn("function home()", DESKTOP)
        self.assertIn("root.cols(deskWin.width > 640", DESKTOP)

    def test_fetch_catalog_and_gated_widget(self):
        # fetch e modo do widget Sistema, nao tipo do catalogo
        self.assertNotIn('type: "fetch"', DESKTOP)
        self.assertIn('root.mode === "fetch" ? fetchComp', WIDGET)
        self.assertIn("/scripts/fetch.py", WIDGET)
        self.assertIn("running: root.visible && Config.desktopEnabled",
                      WIDGET)

    def test_giant_clock_scales_with_block(self):
        self.assertIn("digitSize", WIDGET)
        self.assertIn("root.width * 0.23", WIDGET)


if __name__ == "__main__":
    unittest.main()
