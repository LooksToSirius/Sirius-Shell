"""Regressoes do menu central e das ilhas da barra (2027-01-01).

Slider: FocusRing ancora no pai; dentro de RowLayout virava filho
do layout com a largura do pai e espremia badge+slider na borda
direita (volume sobre o card Agora). Raiz Item + layout interno.
Ilhas: o fundo desenha 7px alem da zona; sem recuo a ponta saia
da janela da barra e o compositor cortava o arredondado.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SLIDER = (ROOT / "components/SiriusSliderRow.qml").read_text(encoding="utf-8")
PANEL = (ROOT / "modules/panel/Panel.qml").read_text(encoding="utf-8")
BAR = (ROOT / "modules/bar/Bar.qml").read_text(encoding="utf-8")


class SliderLayout(unittest.TestCase):
    def test_root_is_item_not_layout(self):
        self.assertIn("\nItem {\n    id: root", SLIDER)
        self.assertIn("RowLayout { id: sliderLayout; anchors.fill: parent", SLIDER)

    def test_focus_ring_outside_layout(self):
        self.assertLess(SLIDER.index("FocusRing"), SLIDER.index("RowLayout { id: sliderLayout"))


class HomeLayout(unittest.TestCase):
    def test_home_height_fits_content(self):
        self.assertIn("tab === \"home\" ? 680 : 820", PANEL)

    def test_right_column_stretches(self):
        self.assertIn("Layout.minimumHeight: 190", PANEL)
        self.assertIn("Volume do microfone", PANEL)

    def test_nav_scrolls_to_active(self):
        self.assertIn("function scrollNavTo(item)", PANEL)
        self.assertIn("panelRoot.scrollNavTo(navItem)", PANEL)
        self.assertIn("panelRoot.scrollNavTo(cfgItem)", PANEL)


class IslandsBar(unittest.TestCase):
    def test_island_zones_inset(self):
        self.assertIn("anchors.leftMargin: Config.barStyle === \"ilhas\" ? 7 : 0", BAR)
        self.assertIn("anchors.rightMargin: Config.barStyle === \"ilhas\" ? 7 : 0", BAR)


if __name__ == "__main__":
    unittest.main()
