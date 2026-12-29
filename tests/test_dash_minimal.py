"""Dashboard Minimalista: so relogio e clima, opt-in, reversivel.

Usuario novo nasce sem (dashboardPreset ""); ligar guarda o
layout anterior e aplica relogio centrado + respiro + clima
centrado no estilo minimalista (transparente); desligar restaura
o anterior guardado. Dono unico de preset: exclusao generalizada.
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
I18N = (ROOT / "config" / "I18n.qml").read_text(encoding="utf-8")

def known_keys():
    """Segmento knownKeys do Config (chaves persistidas)."""
    return CONFIG.split("knownKeys:",1)[1].split("]",1)[0]



def js_round(x):
    return math.floor(x + 0.5)


def minimal_layout(cols, rows):
    """Espelho da formula de Config.dashMinimalLayoutFor."""
    cols = max(4, js_round(cols) or 13)
    rows = max(3, js_round(rows) or 8)
    clock_w = max(3, min(cols, js_round(cols * 5 / 13)))
    clock_h = 3 if rows >= 7 else 2
    gap = 1 if rows >= clock_h + 2 else 0
    weather_w = max(2, min(cols, js_round(cols * 3 / 13)))
    weather_h = max(1, min(2, rows - clock_h - gap))
    clock_row = max(0, math.floor((rows - clock_h - gap - weather_h) / 2))
    return [
        ("clock", js_round((cols - clock_w) / 2), clock_row,
         clock_w, clock_h),
        ("weather", js_round((cols - weather_w) / 2),
         clock_row + clock_h + gap, weather_w, weather_h),
    ]


class MinimalDefaults(unittest.TestCase):
    def test_new_user_without_minimal(self):
        self.assertRegex(CONFIG, r'property string dashboardPreset: ""')
        self.assertIn(
            'readonly property bool dashMinimalEnabled: '
            'dashboardPreset === "minimal"', CONFIG)
        self.assertRegex(CONFIG, r"property var dashboardLayout: \[\]")
        self.assertRegex(CONFIG,
                         r"property var dashboardPreviousLayout: null")

    def test_keys_persist(self):
        for key in ("dashboardPreset", "dashboardLayout",
                    "dashboardPreviousLayout",
                    "dashboardPreviousDesktopEnabled"):
            self.assertIn(f'"{key}"', known_keys())
        self.assertNotIn('"dashMinimalEnabled"', known_keys())


class MinimalLayoutGeometry(unittest.TestCase):
    def test_reference_1920x1080_grid(self):
        # Relogio 5x3 centrado, 1 fileira de respiro, clima 3x2
        # centrado; fileiras 0 e 7 e as laterais vazias.
        layout = {t: (c, r, w, h) for t, c, r, w, h in minimal_layout(13, 8)}
        self.assertEqual(layout["clock"], (4, 1, 5, 3))
        self.assertEqual(layout["weather"], (5, 5, 3, 2))

    def test_only_clock_and_weather_centered(self):
        for cols, rows in ((13, 8), (9, 5), (16, 9), (11, 6)):
            layout = minimal_layout(cols, rows)
            self.assertEqual([t for t, *_ in layout], ["clock", "weather"])
            for type_, col, row, w, h in layout:
                # Centrado: margens laterais diferem no maximo 1
                self.assertLessEqual(abs(col - (cols - col - w)), 1, type_)

    def test_breathing_gap_and_no_overlap(self):
        for cols, rows in ((13, 8), (9, 5), (16, 9), (11, 6),
                           (4, 3), (5, 4), (20, 10)):
            (clock, weather) = minimal_layout(cols, rows)
            if rows >= 5:
                # Pelo menos 1 fileira vazia entre relogio e clima
                self.assertGreaterEqual(
                    weather[2] - (clock[2] + clock[4]), 1, f"{cols}x{rows}")
            cells = {}
            for type_, col, row, w, h in (clock, weather):
                self.assertGreaterEqual(col, 0, type_)
                self.assertGreaterEqual(row, 0, type_)
                self.assertLessEqual(col + w, cols, type_)
                self.assertLessEqual(row + h, rows, type_)
                for x in range(col, col + w):
                    for y in range(row, row + h):
                        self.assertNotIn((x, y), cells,
                                         f"{type_} sobrepoe em {cols}x{rows}")
                        cells[(x, y)] = type_


class MinimalWiring(unittest.TestCase):
    def test_toggle_saves_and_restores_previous(self):
        self.assertIn(
            'set("dashboardPreviousLayout", cloneValue(desktopWidgets))',
            CONFIG)
        self.assertIn("cloneValue(dashboardPreviousLayout)", CONFIG)
        self.assertIn('set("dashboardLayout", layout)', CONFIG)
        for uid in ("dash-minimal-clock", "dash-minimal-weather"):
            self.assertIn(uid, CONFIG)
        # Estilo por widget, sem mexer no desktopStyle global
        self.assertIn('style: "minimalista"', CONFIG)

    def test_presets_are_exclusive_via_single_owner(self):
        self.assertIn('setDashboardPreset("minimal", cols, rows)', CONFIG)
        self.assertIn("else if (dashMinimalEnabled)", CONFIG)
        self.assertNotIn('set("dashMinimalEnabled"', CONFIG)
        self.assertNotIn('set("homeEnabled"', CONFIG)

    def test_settings_switch_menu_and_ipc_with_real_grid(self):
        self.assertIn('I18n.tr("Dashboard Minimalista")', SETTINGS)
        self.assertIn("on: Config.dashMinimalEnabled", SETTINGS)
        self.assertIn('"sirius-desktop","dashminimal"', SETTINGS)
        self.assertIn("function dashminimal()", DESKTOP)
        # No menu ele vive no submenu Dashboards, com check no dono.
        self.assertIn('action: "dashboard:minimal"', DESKTOP)
        self.assertIn('check: Config.dashboardPreset === "minimal"',
                      DESKTOP)

    def test_minimal_presentation_for_print(self):
        self.assertIn('readonly property bool minimal: '
                      'styleId === "minimalista"', WIDGET)
        # Relogio: sem fantasma/trilho, dois-pontos firmes
        self.assertIn("opacity: root.minimal || ck.secs % 2 === 0 ? 1 : 0.3",
                      WIDGET)
        # Clima: sem chips/horas no minimalista
        self.assertIn("visible: !root.minimal && !root.compact", WIDGET)
        # Superficie sem veu fora da edicao
        self.assertIn("opacity: root.minimal ? (root.editMode ? 0.4 : 0)",
                      WIDGET)

    def test_i18n_all_dicts(self):
        # 7 dicionarios com as 2 strings novas (pt-BR e a fonte)
        self.assertEqual(I18N.count('"Dashboard Minimalista":'), 7)
        self.assertEqual(
            I18N.count('"Só relógio e clima, centralizados'), 7)


if __name__ == "__main__":
    unittest.main()
