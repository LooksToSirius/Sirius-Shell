"""Regressoes P1 11-15/18 (teste funcional 2026-12-29).

11 correlacao do player congelada, 12 peak hold morto no estilo
padrao, 13 hover de frequencia assumindo espectro centrado,
14 letra stale/plain nunca exibida, 15 fetch/like perdidos em
troca rapida, 18 mensagem da Moon perdida durante envio.
QML nao executa na VM: os testes prendem os fios no codigo.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


ANALYZER = read("modules/analyzer/Analyzer.qml")
CANVAS = read("components/AnalyzerCanvas.qml")
STAGE = read("modules/player/PlayerStage.qml")
PLAYER = read("modules/player/Player.qml")
SERVICE = read("services/PlayerService.qml")
MOON = read("modules/moon/MoonPanel.qml")


class AnalyzerP1Test(unittest.TestCase):
    def test_correlacao_liga_com_player_aberto(self):
        self.assertIn("const corr = PlayerState.open", ANALYZER)
        self.assertIn("function onOpenChanged() { root.syncMeterNeeds() }",
                      ANALYZER)
        # Pipeline tambem sobe pro player mesmo sem barra.
        self.assertIn("|| PlayerState.open) && !Config.analyzerDemo",
                      ANALYZER)

    def test_peak_hold_no_espectro_padrao_e_repaint(self):
        self.assertIn("paintPeakTicks(ctx, base, maxH, bandX, 0.99)",
                      CANVAS)
        self.assertIn("onPeakHoldChanged: requestPaint()", CANVAS)
        # Faixa repintada cobre o tique acima da montanha.
        self.assertIn("dirtyTop = Math.max(dirtyTop, root.lvlOf(peakHoldMax))",
                      ANALYZER)

    def test_hover_usa_geometria_real_dos_modulos(self):
        self.assertIn('surface.x + Config.analyzerSideWidth("left") + 5',
                      ANALYZER)
        self.assertNotIn("(root.width - root.centerW)/2", ANALYZER)
        self.assertIn("5 * canvas.unit", STAGE)


class LyricsP1Test(unittest.TestCase):
    def test_plain_exibida_e_loading_honesto(self):
        self.assertIn("root.lyricsPlain !== \"\"", PLAYER)
        self.assertIn('I18n.tr("Carregando…")', PLAYER)
        self.assertIn("property bool lyricsLoading", SERVICE)

    def test_stale_limpa_antes_da_resposta(self):
        self.assertIn("if (root._lyricsShownKey !== key)", SERVICE)
        self.assertIn("root.lyrics = []; root.lyricsPlain = \"\"", SERVICE)

    def test_fetch_e_like_enfileiram_em_troca_rapida(self):
        self.assertIn("root._lyricsPending = true", SERVICE)
        self.assertIn("onExited: if (root._lyricsPending)", SERVICE)
        self.assertIn("root._likePending = { key: root.trackKey()",
                      SERVICE)
        self.assertIn("onExited: if (root._likePending)", SERVICE)

    def test_trackkey_separa_live_remaster(self):
        self.assertIn('root.album + "|" + tid', SERVICE)


class MoonSendP1Test(unittest.TestCase):
    def test_envio_durante_envio_enfileira(self):
        self.assertIn("sendQueue = sendQueue.concat", MOON)
        self.assertIn("function dispatchNextQueued()", MOON)
        self.assertIn("onExited: root.dispatchNextQueued()", MOON)

    def test_input_so_limpa_se_aceitou(self):
        self.assertIn("if (root.send(text)) text = \"\"", MOON)
        self.assertIn("&& root.send(input.text))", MOON)
        self.assertNotIn("root.send(text)\n                                        text = \"\"",
                         MOON)

    def test_historico_nao_apaga_local_pendente(self):
        self.assertIn("m.localPending", MOON)
        self.assertIn("const merged = msgs.concat(locals)", MOON)


if __name__ == "__main__":
    unittest.main()
