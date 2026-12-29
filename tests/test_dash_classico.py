"""Dashboard "Classico" (foto azul): layout canonico da tela inicial.

Relogio gigante/sistema/fetch a esquerda, cmatrix/player a direita,
espectro embaixo no centro. dashClassicoLayoutFor e funcao pura
(uids dash-classico-*); homeLayoutFor devolve a mesma geometria com uids
home-* (compat). Ligar guarda o layout do usuario, trocar/reaplicar
nao sobrescreve o guardado, desligar restaura. Dono unico de
preset (dashboardPreset): dashClassicoEnabled/homeEnabled sao
aliases somente-leitura dele, nao persistem.
"""
import math
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")

def known_keys():
    """Segmento knownKeys do Config (chaves persistidas)."""
    return CONFIG.split("knownKeys:",1)[1].split("]",1)[0]



def classico_layout(cols, rows):
    """Espelho da formula de Config._dashClassicoLayout."""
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


class ClassicoLayout(unittest.TestCase):
    def test_reference_1920x1080_grid(self):
        layout = {t: (c, r, w, h) for t, c, r, w, h in classico_layout(13, 8)}
        self.assertEqual(layout["clock"], (0, 0, 5, 2))
        self.assertEqual(layout["system"], (0, 2, 5, 2))
        self.assertEqual(layout["fetch"], (0, 4, 5, 2))
        self.assertEqual(layout["cmatrix"], (9, 0, 4, 3))
        self.assertEqual(layout["media"], (9, 3, 4, 2))
        self.assertEqual(layout["analyzer"], (4, 6, 5, 2))

    def test_no_overlap_real_grids(self):
        for cols, rows in ((13, 8), (9, 5), (16, 9), (11, 6)):
            cells = {}
            for type_, col, row, w, h in classico_layout(cols, rows):
                self.assertGreaterEqual(col, 0, type_)
                self.assertGreaterEqual(row, 0, type_)
                self.assertLessEqual(col + w, cols, type_)
                self.assertLessEqual(row + h, rows, type_)
                for x in range(col, col + w):
                    for y in range(row, row + h):
                        self.assertNotIn((x, y), cells,
                                         f"{type_} sobrepoe em {cols}x{rows}")
                        cells[(x, y)] = type_

    def test_canonical_uids_and_shared_builder(self):
        self.assertIn("function dashClassicoLayoutFor(cols, rows)",
                      CONFIG)
        self.assertIn("function _dashClassicoLayout(cols, rows, uids)",
                      CONFIG)
        for uid in ("dash-classico-clock", "dash-classico-system", "dash-classico-fetch",
                    "dash-classico-cmatrix", "dash-classico-media",
                    "dash-classico-analyzer"):
            self.assertIn(f'"{uid}"', CONFIG)
        # Compat: tela inicial mantem uids e a mesma geometria.
        self.assertIn("function homeLayoutFor(cols, rows)", CONFIG)
        for uid in ("home-clock", "home-system", "home-fetch",
                    "home-cmatrix", "home-media", "home-analyzer"):
            self.assertIn(f'"{uid}"', CONFIG)
        # Formula uma vez so: os dois wrappers chamam o builder.
        self.assertEqual(
            CONFIG.count("return _dashClassicoLayout(cols, rows,"), 2)


class ClassicoConfig(unittest.TestCase):
    def test_alias_is_readonly_and_not_persisted(self):
        self.assertIn(
            'readonly property bool dashClassicoEnabled: '
            'dashboardPreset === "classico"', CONFIG)
        self.assertIn(
            'readonly property bool homeEnabled: '
            'dashboardPreset === "classico"', CONFIG)
        self.assertNotIn('"dashClassicoEnabled"', known_keys())
        self.assertNotIn('"homeEnabled"', known_keys())
        self.assertRegex(CONFIG, r'property string dashboardPreset: ""')

    def test_apply_switch_and_restore_semantics(self):
        self.assertIn("function setDashClassicoEnabled(on, cols, rows)",
                      CONFIG)
        body = CONFIG.split("function setDashClassicoEnabled", 1)[1]
        body = body.split("\n    function setHomeEnabled", 1)[0]
        # Ligar/desligar passa pelo dono unico; desligar so limpa
        # se o ativo for o Classico (guardado restaura la dentro).
        self.assertIn('setDashboardPreset("classico", cols, rows)', body)
        self.assertIn("else if (dashClassicoEnabled)", body)
        self.assertIn('setDashboardPreset("", cols, rows)', body)
        self.assertNotIn('set("dashboardPreviousLayout"', body)


if __name__ == "__main__":
    unittest.main()
