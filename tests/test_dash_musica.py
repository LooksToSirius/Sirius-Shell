"""Dashboard Musica: opt-in, reversivel, player+espectro+relogio.

Nao ha widget de letra no desktop (letra so no Player expandido),
entao o preset usa media (capa/transporte), analyzer (espectro) e
clock existentes. Nasce desligado; ligar guarda o layout anterior
e aplica media hero a esquerda, relogio topo-direita e espectro em
faixa larga embaixo; desligar restaura o anterior guardado.
Dono unico de preset (dashboardPreset): trocar de dashboard nao
sobrescreve o guardado nem um preset restaura o layout do outro.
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



def js_round(x):
    return math.floor(x + 0.5)


def music_dash_layout(cols, rows):
    """Espelho da formula de Config.musicDashLayoutFor."""
    cols = max(4, js_round(cols) or 13)
    rows = max(3, js_round(rows) or 8)
    analyzer_h = 3 if rows >= 7 else 2 if rows >= 5 else 1
    main_h = rows - analyzer_h
    media_w = max(2, min(cols - 2, js_round(cols * 8 / 13)))
    clock_h = main_h if main_h <= 3 else 2
    return [
        ("media", 0, 0, media_w, main_h),
        ("clock", media_w, 0, cols - media_w, clock_h),
        ("analyzer", 0, main_h, cols, analyzer_h),
    ]


class MusicDashDefaults(unittest.TestCase):
    def test_new_user_without_dashboard(self):
        self.assertRegex(CONFIG, r'property string dashboardPreset: ""')
        self.assertIn(
            'readonly property bool musicDashEnabled: '
            'dashboardPreset === "musica"', CONFIG)
        self.assertRegex(CONFIG, r"property var desktopWidgets: \[\]")
        self.assertRegex(CONFIG, r"property var dashboardLayout: \[\]")
        self.assertRegex(CONFIG,
                         r"property var dashboardPreviousLayout: null")

    def test_keys_persist(self):
        for key in ("dashboardPreset", "dashboardLayout",
                    "dashboardPreviousLayout",
                    "dashboardPreviousDesktopEnabled"):
            self.assertIn(f'"{key}"', known_keys())
        self.assertNotIn('"musicDashEnabled"', known_keys())


class MusicDashLayoutGeometry(unittest.TestCase):
    def test_reference_1920x1080_grid(self):
        layout = {t: (c, r, w, h)
                  for t, c, r, w, h in music_dash_layout(13, 8)}
        self.assertEqual(layout["media"], (0, 0, 8, 5))
        self.assertEqual(layout["clock"], (8, 0, 5, 2))
        self.assertEqual(layout["analyzer"], (0, 5, 13, 3))

    def test_only_player_spectrum_clock(self):
        types = [t for t, *_ in music_dash_layout(13, 8)]
        self.assertEqual(types, ["media", "clock", "analyzer"])
        # Sem widget de letra no desktop: nada de tipo lyrics no
        # catalogo nem no switch de conteudo.
        self.assertNotIn('"lyrics"', DESKTOP)
        self.assertNotIn('case "lyrics"', WIDGET)
        for uid in ("dash-musica-media", "dash-musica-clock",
                    "dash-musica-analyzer"):
            self.assertIn(uid, CONFIG)

    def test_no_overlap_real_grids(self):
        for cols, rows in ((13, 8), (9, 5), (16, 9), (11, 6), (4, 3)):
            cells = {}
            for type_, col, row, w, h in music_dash_layout(cols, rows):
                self.assertGreaterEqual(col, 0, type_)
                self.assertGreaterEqual(row, 0, type_)
                self.assertGreaterEqual(w, 2, type_)
                self.assertLessEqual(col + w, cols, type_)
                self.assertLessEqual(row + h, rows, type_)
                for x in range(col, col + w):
                    for y in range(row, row + h):
                        self.assertNotIn((x, y), cells,
                                         f"{type_} sobrepoe em {cols}x{rows}")
                        cells[(x, y)] = type_


class MusicDashWiring(unittest.TestCase):
    def test_toggle_saves_and_restores_previous(self):
        self.assertIn(
            'set("dashboardPreviousLayout", cloneValue(desktopWidgets))',
            CONFIG)
        self.assertIn("cloneValue(dashboardPreviousLayout)", CONFIG)
        self.assertIn('set("dashboardLayout", layout)', CONFIG)

    def test_presets_do_not_fight_via_single_owner(self):
        self.assertIn('setDashboardPreset("musica", cols, rows)', CONFIG)
        self.assertIn("else if (musicDashEnabled)", CONFIG)
        self.assertNotIn('set("musicDashEnabled"', CONFIG)
        self.assertNotIn('set("homeEnabled"', CONFIG)

    def test_settings_toggle_and_ipc_with_real_grid(self):
        self.assertIn('I18n.tr("Dashboard Música")', SETTINGS)
        self.assertIn("on: Config.musicDashEnabled", SETTINGS)
        self.assertIn('"sirius-desktop","musica"', SETTINGS)
        self.assertIn("function musica()", DESKTOP)
        self.assertIn("Config.setMusicDashEnabled(!Config.musicDashEnabled",
                      DESKTOP)


if __name__ == "__main__":
    unittest.main()
