"""Layout do painel da Moon: bolha do usuario e avatar.

Regressoes do print de 2026-12-29: mensagem do usuario virava
coluna vertical de 1 letra/linha (largura circular via
contentWidth do TextEdit ja quebrado), avatar do cabecalho vazio
(glifo ausente na fonte da interface) e fundo vazando borrado
pela transparencia do inset.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PANEL = (ROOT / "modules" / "moon" / "MoonPanel.qml").read_text(encoding="utf-8")
TEXT = (ROOT / "modules" / "moon" / "MoonMessageText.qml").read_text(encoding="utf-8")


class MoonPanelLayoutTest(unittest.TestCase):
    def test_bolha_nao_mede_contentwidth_quebrado(self):
        self.assertNotIn("bubbleText.contentWidth", PANEL)
        self.assertIn("measure.implicitWidth", PANEL)
        self.assertIn("wrapMode: Text.NoWrap", PANEL)
        self.assertIn("list.width * 0.78", PANEL)
        self.assertIn("width: msgItem.bubbleWidth - 28", PANEL)

    def test_textedit_sem_lineheight_e_quebra_palavra_longa(self):
        # TextEdit nao tem lineHeight; declarar derruba a shell.
        self.assertNotIn("lineHeight:", TEXT)
        self.assertIn("TextEdit.WrapAnywhere", TEXT)

    def test_avatar_lua_da_nerd_font_embutida(self):
        # Lexend nao tem U+263E; fa-moon_o existe na fonte embutida.
        self.assertNotIn('"☾"', PANEL)
        self.assertIn(r'"\uf186"', PANEL)
        self.assertIn('"JetBrainsMono Nerd Font"', PANEL)

    def test_inset_opaco_contra_vazamento_do_fundo(self):
        self.assertIn("Qt.rgba(0, 0, 0, 0.55)", PANEL)


if __name__ == "__main__":
    unittest.main()
