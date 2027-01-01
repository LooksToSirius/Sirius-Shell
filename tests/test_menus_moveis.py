"""Menus moviveis: ancorado por padrao, arrasto deliberado destaca,
posicao lembrada por menu/monitor, reancorar volta ao padrao.
Movimento contido: elevacao, sombra e inclinacao leve, sem
deformacao de gelatina."""
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


class MenusMoveis(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mover = read("components/MenuMover.qml")
        cls.config = read("config/Config.qml")
        cls.panel = read("modules/panel/Panel.qml")
        cls.morph = read("components/MorphSurface.qml")
        cls.surface = read("components/SiriusSurface.qml")

    def test_default_is_anchored_pixel_for_pixel(self):
        # Sem posicao salva o x/y e exatamente a ancora de fabrica.
        self.assertIn(": anchoredX", self.mover)
        self.assertIn(": anchoredY", self.mover)
        self.assertIn('saved.mode === "free"', self.mover)
        # Compacto continua nascendo centrado na capsula clicada.
        self.assertIn("triggerX - menuW / 2", self.panel)

    def test_compact_shares_one_free_position(self):
        self.assertIn('menuKey: root.compact ? "compact" : "panel"',
                      self.panel)

    def test_all_movable_surfaces_wired(self):
        for rel, key in [
                ("modules/launcher/Launcher.qml", "launcher"),
                ("modules/powermenu/PowerMenu.qml", "power"),
                ("modules/player/Player.qml", "player"),
                ("modules/shelf/Shelf.qml", "shelf")]:
            src = read(rel)
            self.assertIn("MenuMover", src, rel)
            self.assertIn('menuKey: "%s"' % key, src, rel)

    def test_position_persisted_normalized_per_monitor(self):
        self.assertIn("property var menuPositions", self.config)
        self.assertIn('"menuPositions"', self.config)
        self.assertIn("function resetMenuPositions()", self.config)
        self.assertIn("monitor: monitor", self.mover)
        self.assertIn("screenW - menuW", self.mover)
        # Salva no soltar, nao por frame do arrasto.
        drag = self.mover.split("onPositionChanged")[1]
        self.assertNotIn("saveFree", drag.split("onReleased")[0])

    def test_snap_clamp_and_reanchor(self):
        self.assertIn("function snapAxis", self.mover)
        self.assertIn("function clampX", self.mover)
        self.assertIn("onDoubleClicked: root.reanchor()", self.mover)
        self.assertIn('mode: "anchored"', self.mover)
        # Limiar antes de destacar: clique no cabecalho e clique.
        self.assertIn("< 6", self.mover)

    def test_motion_is_contained_no_jelly(self):
        # Elevacao + sombra crescendo + inclinacao leve pela
        # velocidade; nada de skew/esticar (gelatina vetada).
        self.assertIn("shadowBoost", self.surface)
        self.assertIn("dragLift", self.morph)
        self.assertIn("rotation: dragTilt", self.morph)
        self.assertNotIn("0.008 * dragLift", self.morph)
        for src in (self.mover, self.morph):
            self.assertNotIn("Scale {", src)
            self.assertNotIn("xScale", src)
        # Inclinacao com teto pequeno e respeito ao estilo de
        # animacao minimalista/desligada.
        self.assertIn("Math.min(0.8", self.mover)
        self.assertIn("Motion.continuous", self.mover)

    def test_keyboard_and_escape(self):
        self.assertIn("Keys.onEscapePressed", self.mover)
        self.assertIn("Qt.Key_Left", self.mover)
        self.assertIn("activeFocusOnTab", self.mover)

    def test_drag_is_fixed_fullscreen_surface_1_to_1(self):
        # Bug 2027-01-01: mover a janela por margins a cada evento
        # fazia o menu parar no meio do caminho. No arrasto a
        # janela fica fixa tela-cheia, mascara cheia, conteudo
        # segue posX/posY dentro dela.
        for rel in ("modules/panel/Panel.qml",
                    "modules/launcher/Launcher.qml",
                    "modules/powermenu/PowerMenu.qml",
                    "modules/shelf/Shelf.qml"):
            src = read(rel)
            self.assertIn("mover.dragging ? 0 : mover.posX", src, rel)
            self.assertIn("mover.dragging ? dragMask", src, rel)
        for rel in ("modules/panel/Panel.qml",
                    "modules/launcher/Launcher.qml",
                    "modules/powermenu/PowerMenu.qml"):
            src = read(rel)
            self.assertIn("dragOffsetX: mover.dragging ? mover.posX : 0",
                          src, rel)
            self.assertIn("dragActive: mover.dragging", src, rel)
        # Player ja e janela fixa; so a mascara cheia entra.
        player = read("modules/player/Player.qml")
        self.assertIn("mover.dragging ? dragMask : surface", player)
        # Escala/inclinacao sem Behavior atrasando no arrasto.
        self.assertIn("duration: 90", self.morph)
        self.assertIn("dragOffsetX", self.morph)

    def test_drag_follows_global_cursor_not_local(self):
        # Bug 2027-01-01: coordenada local do MouseArea ficava pra
        # tras e o menu parava no meio do caminho. A verdade e o
        # cursor global do Hyprland, so durante o gesto.
        self.assertIn("scripts/cursorpos.py", self.mover)
        self.assertIn("function globalMoved", self.mover)
        self.assertIn("startX + (gx - pressGlobalX)", self.mover)
        script = read("scripts/cursorpos.py")
        self.assertIn("cursorpos", script)
        # Velocidade limitada e suavizada: gesto rapido nao pode
        # explodir inclinacao/escala.
        self.assertIn("Math.max(-2500, Math.min(2500", self.mover)
        self.assertIn("velX * 0.7 + vx * 0.3", self.mover)
        self.assertNotIn("0.008 * mover.lift",
                         read("modules/player/Player.qml"))
        self.assertNotIn("0.008 * mover.lift",
                         read("modules/shelf/Shelf.qml"))

    def test_settings_reset_exists(self):
        settings = read("modules/settings/SettingsContent.qml")
        self.assertIn("Config.resetMenuPositions()", settings)


if __name__ == "__main__":
    unittest.main()
