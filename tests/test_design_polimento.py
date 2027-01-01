import os, re, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f: return f.read()

class DesignPolimento(unittest.TestCase):
    def test_sombra_neutra_tokens(self):
        s = read("components/SiriusSurface.qml")
        for token in ("Design.shadowColor", "Design.shadowBlur",
                      "Design.shadowOffsetY", "shadowEnabled: true"):
            self.assertIn(token, s)
        self.assertNotIn("glow", s.lower().replace("sem glow", ""))
    def test_tooltip_unico_da_barra(self):
        self.assertTrue(os.path.exists(os.path.join(
            ROOT, "components/SiriusTooltip.qml")))
        self.assertIn("SiriusTooltip", read("components/Capsule.qml"))
        bar = read("modules/bar/Bar.qml")
        self.assertGreaterEqual(bar.count("tooltip: I18n.tr("), 14)
        # Mascara no conteudo (tooltip cabe); com autohide e a
        # barra escondida, a mascara vira a faixa da borda.
        self.assertIn("mask: Region { item: root.autoHidden"
                      " ? edgeStrip : barContent }", bar)
    def test_tooltip_acima_dos_irmaos(self):
        # z interno nao basta: delegado irmao seguinte cobre o
        # texto. Tooltip levanta a cadeia de pais e restaura.
        s = read("components/SiriusTooltip.qml")
        self.assertIn("function _raise()", s)
        self.assertIn("function _lower()", s)
        self.assertIn("_raise(); delay.restart()", s)
    def test_stagger_limitado_oito(self):
        for f in ("modules/overview/Overview.qml",
                  "modules/desktop/Desktop.qml",
                  "modules/notifications/Notifications.qml",
                  "modules/powermenu/PowerMenu.qml",
                  "modules/launcher/Launcher.qml",
                  "modules/panel/Panel.qml"):
            for m in re.findall(r"Math\.min\((?:index|entryIndex), (\d+)\)",
                                read(f)):
                self.assertLessEqual(int(m), 7, f)
    def test_lock_coreografia_sem_tocar_pam(self):
        s = read("modules/lock/Lock.qml")
        self.assertIn("blockOpacity(0)", s)
        self.assertIn("blockOpacity(2)", s)
        self.assertIn('config: "login"', s)
        self.assertIn("PamResult.Success", s)
    def test_prateleira_coreografia_painel(self):
        s = read("modules/shelf/Shelf.qml")
        self.assertIn("Motion.exit", s)
        self.assertIn("Motion.easeExit", s)
        self.assertIn("Motion.stagger * 2", s)
    def test_sem_easing_solto_nos_arquivos_novos(self):
        for f in ("components/SiriusTooltip.qml",
                  "components/SiriusSurface.qml"):
            self.assertNotIn("Easing.", read(f))

if __name__ == "__main__":
    unittest.main()
