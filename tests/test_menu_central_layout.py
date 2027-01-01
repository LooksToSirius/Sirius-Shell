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
ROW = (ROOT / "components/BarWidgetRow.qml").read_text(encoding="utf-8")
SWITCH = (ROOT / "components/SiriusSwitchRow.qml").read_text(encoding="utf-8")
SETTINGS = (ROOT / "modules/settings/SettingsContent.qml").read_text(encoding="utf-8")


class SliderLayout(unittest.TestCase):
    def test_root_is_item_not_layout(self):
        self.assertIn("\nItem {\n    id: root", SLIDER)
        self.assertIn("RowLayout { id: sliderLayout; anchors.fill: parent", SLIDER)

    def test_focus_ring_outside_layout(self):
        self.assertLess(SLIDER.index("FocusRing"), SLIDER.index("RowLayout { id: sliderLayout"))


class HomeLayout(unittest.TestCase):
    def test_home_height_fits_content(self):
        # 680 fixo cortava a fileira inferior na borda do
        # Flickable; altura deriva do conteudo real.
        self.assertIn("readonly property real homeH: content.implicitHeight", PANEL)
        self.assertIn("headerCol.implicitHeight + Design.space14", PANEL)
        self.assertIn('tab === "home" ? Math.max(680, homeH) : 820', PANEL)

    def test_right_column_stretches(self):
        self.assertIn("Layout.minimumHeight: 190", PANEL)
        self.assertIn("Volume do microfone", PANEL)

    def test_nav_scrolls_to_active(self):
        self.assertIn("function scrollNavTo(item)", PANEL)
        self.assertIn("panelRoot.scrollNavTo(navItem)", PANEL)
        self.assertIn("panelRoot.scrollNavTo(cfgItem)", PANEL)


class BarWidgetDrag(unittest.TestCase):
    def test_row_snaps_to_real_slots(self):
        # Passo fixo de 52 punha a linha sobre o rotulo CENTER;
        # agora encaixa nos slots medidos nas configuracoes.
        self.assertIn("property var slotOffsets", ROW)
        self.assertIn("function nearestSlot(y)", ROW)
        self.assertIn("root.slotOffset(root.nearestSlot(dragProxy.y))", ROW)
        self.assertIn("function barSlotOffsets(zone, index)", SETTINGS)
        self.assertIn("widgetRow.slotOffsets =", SETTINGS)

    def test_row_and_switch_implicit_height(self):
        self.assertIn("implicitHeight: 52", ROW)
        self.assertIn("implicitHeight: glyph", SWITCH)


class IslandsBar(unittest.TestCase):
    def test_island_zones_inset(self):
        self.assertIn("anchors.leftMargin: Config.barStyle === \"ilhas\" ? 7 : 0", BAR)
        self.assertIn("anchors.rightMargin: Config.barStyle === \"ilhas\" ? 7 : 0", BAR)


if __name__ == "__main__":
    unittest.main()
