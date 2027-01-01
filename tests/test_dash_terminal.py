"""Dashboard Terminal: preset tmux (fetch/cmatrix/htop/pipes).

Opt-in e reversivel pelo dono unico de preset
(dashboardPreset): usuario novo nasce sem, ligar guarda o layout
anterior, desligar restaura. Tiling cheio sem sobreposicao.
Widget htop le /proc de verdade via scripts/htop.py, gated.
"""
import importlib.util
import math
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")
DESKTOP = (ROOT / "modules" / "desktop" / "Desktop.qml").read_text(
    encoding="utf-8")
WIDGET = (ROOT / "modules" / "desktop" / "DesktopWidget.qml").read_text(
    encoding="utf-8")
HTOP_QML = (ROOT / "modules" / "desktop" / "HtopWidget.qml").read_text(
    encoding="utf-8")
SETTINGS = (ROOT / "modules" / "settings" / "SettingsContent.qml"
            ).read_text(encoding="utf-8")

def known_keys():
    """Segmento knownKeys do Config (chaves persistidas)."""
    return CONFIG.split("knownKeys:",1)[1].split("]",1)[0]


spec = importlib.util.spec_from_file_location(
    "htop", ROOT / "scripts" / "htop.py")
htop = importlib.util.module_from_spec(spec)
spec.loader.exec_module(htop)


def terminal_layout(cols, rows):
    """Espelho da formula de Config.dashTerminalLayoutFor."""
    cols = max(4, round(cols) or 13)
    rows = max(3, round(rows) or 8)
    # JS Math.round arredonda .5 pra cima; round() do Python nao.
    def js_round(x):
        return math.floor(x + 0.5)
    left_w = max(2, min(cols - 2, js_round(cols * 5 / 13)))
    htop_w = max(2, min(cols - 2, js_round(cols * 8 / 13)))
    top_h = max(1, min(rows - 1, js_round(rows * 3 / 8)))
    return [
        ("fetch", 0, 0, left_w, top_h),
        ("cmatrix", left_w, 0, cols - left_w, top_h),
        ("htop", 0, top_h, htop_w, rows - top_h),
        ("pipes", htop_w, top_h, cols - htop_w, rows - top_h),
    ]


class DashTerminalDefaults(unittest.TestCase):
    def test_new_user_without_dashboard(self):
        self.assertRegex(CONFIG, r'property string dashboardPreset: ""')
        self.assertIn(
            'readonly property bool dashTerminalEnabled: '
            'dashboardPreset === "terminal"', CONFIG)
        self.assertRegex(CONFIG, r"property var dashboardLayout: \[\]")
        self.assertRegex(
            CONFIG, r"property var dashboardPreviousLayout: null")

    def test_keys_persist(self):
        for key in ("dashboardPreset", "dashboardLayout",
                    "dashboardPreviousLayout",
                    "dashboardPreviousDesktopEnabled"):
            self.assertIn(f'"{key}"', known_keys())
        self.assertNotIn('"dashTerminalEnabled"', known_keys())


class DashTerminalGeometry(unittest.TestCase):
    def test_reference_1920x1080_grid(self):
        layout = {t: (c, r, w, h)
                  for t, c, r, w, h in terminal_layout(13, 8)}
        self.assertEqual(layout["fetch"], (0, 0, 5, 3))
        self.assertEqual(layout["cmatrix"], (5, 0, 8, 3))
        self.assertEqual(layout["htop"], (0, 3, 8, 5))
        self.assertEqual(layout["pipes"], (8, 3, 5, 5))

    def test_full_tiling_no_overlap_real_grids(self):
        for cols, rows in ((13, 8), (9, 5), (16, 9), (11, 6), (4, 3)):
            cells = {}
            for type_, col, row, w, h in terminal_layout(cols, rows):
                self.assertGreaterEqual(col, 0, type_)
                self.assertGreaterEqual(row, 0, type_)
                self.assertLessEqual(col + w, cols, type_)
                self.assertLessEqual(row + h, rows, type_)
                self.assertGreater(w, 0, type_)
                self.assertGreater(h, 0, type_)
                for x in range(col, col + w):
                    for y in range(row, row + h):
                        self.assertNotIn(
                            (x, y), cells,
                            f"{type_} sobrepoe em {cols}x{rows}")
                        cells[(x, y)] = type_
            self.assertEqual(len(cells), cols * rows,
                             f"buraco no tiling {cols}x{rows}")


class DashTerminalWiring(unittest.TestCase):
    def test_toggle_saves_and_restores_previous(self):
        self.assertIn(
            'set("dashboardPreviousLayout", cloneValue(desktopWidgets))',
            CONFIG)
        self.assertIn("cloneValue(dashboardPreviousLayout)", CONFIG)
        self.assertIn('set("dashboardLayout", layout)', CONFIG)
        for uid in ("dash-terminal-fetch", "dash-terminal-cmatrix",
                    "dash-terminal-htop", "dash-terminal-pipes"):
            self.assertIn(uid, CONFIG)
        self.assertIn('style: "solido"', CONFIG)

    def test_mutually_exclusive_via_single_owner(self):
        # Sem flag propria: ligar/desligar passa pelo dono unico e
        # ninguem escreve nos aliases *Enabled.
        self.assertIn('setDashboardPreset("terminal", cols, rows)', CONFIG)
        self.assertIn("else if (dashTerminalEnabled)", CONFIG)
        self.assertNotIn('set("dashTerminalEnabled"', CONFIG)
        self.assertNotIn('set("homeEnabled"', CONFIG)

    def test_settings_switch_and_ipc_with_real_grid(self):
        self.assertIn('I18n.tr("Dashboard Terminal")', SETTINGS)
        self.assertIn("on: Config.dashTerminalEnabled", SETTINGS)
        self.assertIn('"sirius-desktop","terminal"', SETTINGS)
        self.assertIn("function terminal()", DESKTOP)
        self.assertIn("Config.setDashTerminalEnabled(", DESKTOP)

    def test_htop_catalog_and_gated_widget(self):
        # htop e modo do widget Sistema, nao tipo do catalogo
        self.assertNotIn('type: "htop"', DESKTOP)
        self.assertIn('root.mode === "htop" ? htopComp', WIDGET)
        self.assertIn("/scripts/htop.py", HTOP_QML)
        self.assertIn("running: root.visible && Config.desktopEnabled",
                      HTOP_QML)
        self.assertIn('"$ cmatrix"', WIDGET)
        self.assertIn('"$ pipes.sh"', WIDGET)


class HtopScript(unittest.TestCase):
    def test_parse_cpu_lines(self):
        text = ("cpu  100 0 100 800 0 0 0 0 0 0\n"
                "cpu0 50 0 50 400 0 0 0 0 0 0\n"
                "intr 123\n")
        parsed = htop.parse_cpu_lines(text)
        self.assertEqual(parsed["cpu"], (1000, 800))
        self.assertEqual(parsed["cpu0"], (500, 400))

    def test_cpu_percent_delta(self):
        self.assertEqual(htop.cpu_percent((1000, 800), (2000, 1300)), 50.0)
        self.assertEqual(htop.cpu_percent((1000, 800), (1000, 800)), -1.0)
        self.assertEqual(htop.cpu_percent(None, (1, 1)), -1.0)

    def test_parse_meminfo_and_block(self):
        mem = htop.parse_meminfo(
            "MemTotal:       16384000 kB\nMemAvailable:   8192000 kB\n"
            "SwapTotal:       2097152 kB\nSwapFree:        2097152 kB\n"
            "HugePages_Total:       0\n")
        block = htop.mem_block(mem, "MemTotal", "MemAvailable")
        self.assertEqual(block["usedKb"], 8192000)
        self.assertAlmostEqual(block["pct"], 50.0)
        self.assertEqual(
            htop.mem_block({}, "MemTotal", "MemAvailable")["pct"], -1.0)

    def test_parse_proc_stat_comm_with_spaces(self):
        fields = ["S"] + ["0"] * 10 + ["300", "100"] + ["0"] * 8 + ["250"]
        text = f"4242 (meu proc (x)) " + " ".join(fields) + "\n"
        info = htop.parse_proc_stat(text)
        self.assertEqual(info["pid"], 4242)
        self.assertEqual(info["comm"], "meu proc (x)")
        self.assertEqual(info["ticks"], 400)
        self.assertEqual(info["rssKb"], 250 * htop.PAGE_KB)
        self.assertIsNone(htop.parse_proc_stat("lixo"))


if __name__ == "__main__":
    unittest.main()
