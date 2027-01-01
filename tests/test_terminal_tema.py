"""Tema do Kitty seguindo a paleta da Sirius.

Defeito de origem: o terminal ficava com o tema manual antigo (azul
lavanda) enquanto a shell ja estava rosa pelo wallpaper, porque nada
regenerava as cores do Kitty na troca de paleta. Spicetify e navegador
sincronizavam, o terminal nao.
"""
import colorsys
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load(name):
    spec = importlib.util.spec_from_file_location(
        name, ROOT / "scripts" / (name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


system = load("system")
terminal = load("terminal")

PINK = {"themeSource": "custom", "surfaceTone": "cinza",
        "customColors": {"primary": "#feb0d1", "background": "#191114",
                         "surface": "#211a1e", "text": "#eedfe3",
                         "accent": "#f2bb98"}}


def hue(hexs):
    h = hexs.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return colorsys.rgb_to_hls(r, g, b)[0] * 360


class KittyPaletteTest(unittest.TestCase):
    def test_fundo_no_degrau_dos_paineis(self):
        colors = system.kitty_colors(PINK)
        # Cinza tingido: um degrau acima do fundo da paleta, nao o
        # fundo cru nem preto puro.
        self.assertNotEqual(colors["background"], "#191114")
        self.assertNotEqual(colors["background"], "#030308")
        self.assertEqual(colors["foreground"], "#eedfe3")
        self.assertEqual(colors["cursor"], "#feb0d1")

    def test_preto_profundo_acompanha_o_tom(self):
        colors = system.kitty_colors(
            {**PINK, "surfaceTone": "preto-profundo"})
        self.assertEqual(colors["background"], "#030308")

    def test_ansi_continua_legivel(self):
        colors = system.kitty_colors(PINK)
        # Harmonizado com a paleta rosa, mas verde segue verde,
        # azul segue azul e amarelo nao vira vermelho.
        self.assertTrue(60 < hue(colors["color2"]) < 160, colors["color2"])
        self.assertTrue(190 < hue(colors["color4"]) < 280, colors["color4"])
        self.assertTrue(25 < hue(colors["color3"]) < 70, colors["color3"])
        for i in range(16):
            self.assertRegex(colors["color%d" % i], r"^#[0-9a-f]{6}$")

    def test_managed_tem_cores_e_splits(self):
        src = (ROOT / "scripts" / "system.py").read_text(encoding="utf-8")
        self.assertIn('theme == "sirius"', src)
        self.assertIn("kitty_color_lines(c, pal)", src)
        self.assertIn("launch --location=vsplit", src)
        self.assertIn("launch --location=hsplit", src)
        self.assertIn("tab_bar_min_tabs 2", src)

    def test_paleta_trocou_terminal_sincroniza(self):
        # Paleta/tom novos sincronizam pelo processo unico
        # theme-sync, que regenera o Kitty no tema Sirius.
        src = (ROOT / "theme" / "Theme.qml").read_text(encoding="utf-8")
        self.assertIn("scripts/theme-sync.py", src)
        self.assertIn("onSurfaceToneChanged", src)
        sync = (ROOT / "scripts" / "theme-sync.py").read_text(
            encoding="utf-8")
        self.assertIn('c.get("sysTermTheme") == "sirius"', sync)
        self.assertIn("apply_kitty", sync)

    def test_preset_sem_nome_de_obra_de_terceiro(self):
        # Ordem do autor: nada de nome de jogo ou obra de terceiro
        # nos temas da shell publica. O preset azul profundo e
        # proprio da Sirius, e a descricao nao referencia obra.
        src = (ROOT / "theme" / "Theme.qml").read_text(encoding="utf-8")
        self.assertIn('id: "sirius-abismo"', src)
        self.assertIn('name: I18n.tr("Sirius Abismo")', src)
        self.assertNotIn("Rain World", src)
        self.assertNotIn("rain-world", src)
        i18n = (ROOT / "config" / "I18n.qml").read_text(encoding="utf-8")
        self.assertEqual(
            i18n.count("Azul profundo e ciano abissal"), 7)
        self.assertNotIn("de iterador", i18n)

    def test_sincronizacao_nao_perde_troca_rapida(self):
        # Troca de paleta com a sincronizacao anterior ainda rodando
        # marca again e roda de novo ao sair: a ultima vence.
        src = (ROOT / "theme" / "Theme.qml").read_text(encoding="utf-8")
        # Um processo so: um again basta pra ultima troca vencer.
        self.assertEqual(src.count("property bool again"), 1)
        self.assertEqual(src.count("again = false; running = true"), 1)

    def test_catalogo_tem_sirius_primeiro(self):
        src = (ROOT / "scripts" / "terminal.py").read_text(encoding="utf-8")
        self.assertIn('"id": "sirius"', src)
        preview = terminal._sirius_preview(PINK)
        self.assertEqual(len(preview), 8)
        self.assertEqual(preview[0],
                         system.kitty_colors(PINK)["background"])


if __name__ == "__main__":
    unittest.main()
