"""Wallpaper animado por shader: catalogo, seletor, config, QML."""
import json
import os
import re
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import wallpapers  # noqa: E402

SHADERS = ["nebulosa-violeta", "aurora-verde", "curvas-ambar",
           "cristal-azul", "fluxo-rosa", "malha-turquesa"]


def read(*parts):
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as f:
        return f.read()


class CatalogoTest(unittest.TestCase):
    def test_seis_shaders_com_fonte_qsb_e_quadro(self):
        base = os.path.join(ROOT, "assets", "wallpapers-shader")
        for sid in SHADERS:
            self.assertTrue(os.path.isfile(
                os.path.join(base, "sirius-shader-%s.jpg" % sid)), sid)
            self.assertTrue(os.path.isfile(
                os.path.join(base, "shaders", sid + ".frag")), sid)
            qsb = os.path.join(base, "shaders", sid + ".frag.qsb")
            self.assertTrue(os.path.isfile(qsb), sid)
            self.assertGreater(os.path.getsize(qsb), 1000, sid)
        self.assertTrue(os.path.isfile(
            os.path.join(base, "logo-mask-padded.png")))

    def test_shader_declara_uniformes_de_audio(self):
        for sid in SHADERS:
            src = read("assets", "wallpapers-shader", "shaders",
                       sid + ".frag")
            for uni in ("u_res", "u_time", "u_logo", "u_audio",
                        "u_audio2", "u_intensity"):
                self.assertIn(uni, src, (sid, uni))
            # Reacao de verdade: audio entra na conta, nao so declara.
            self.assertRegex(src, r"u_audio[12]?\.[xyzw]\s*\*\s*u_intensity")

    def test_bandas_normalizadas_para_reacao_visivel(self):
        # A media crua do cava vive em 0.01..0.03 em volume normal;
        # sem normalizacao a reacao modulava menos de 1%.
        qml = read("modules", "background", "AnimatedWallpaper.qml")
        self.assertIn("Math.sqrt(v) * 2.2", qml)
        self.assertIn("norm(rangeAvg(parts, 8, 24))", qml)

    def test_mascara_da_logo_tem_respiro_sem_janela_retangular(self):
        # A mascara e 1536 com a logo de 1024 centrada: o canal G
        # (glow) morre sozinho muito antes da borda da caixa. A
        # janela retangular de fade desenhava a faixa do quadrado
        # no fluxo-rosa, entao ela nao pode voltar.
        import struct
        with open(os.path.join(ROOT, "assets", "wallpapers-shader",
                               "logo-mask-padded.png"), "rb") as f:
            cab = f.read(24)
        largura, altura = struct.unpack(">II", cab[16:24])
        self.assertEqual((largura, altura), (1536, 1536))
        qml = read("modules", "background", "AnimatedWallpaper.qml")
        # Logo do mesmo tamanho em todos os wallpapers: os seis
        # shaders usam o mesmo size (0.63 com a mascara com respiro).
        self.assertEqual(qml.count("size: 0.63"), 6)
        for sid in SHADERS:
            src = read("assets", "wallpapers-shader", "shaders",
                       sid + ".frag")
            self.assertNotIn("edge.x * edge.y", src, sid)
            self.assertIn("glow * 0.35 * u_logo_amount", src, sid)

    def test_seletor_lista_animados_com_id(self):
        items, error = wallpapers.list_items("/pasta-que-nao-existe")
        # Pasta do usuario inexistente: erro, mas embutidos a parte.
        items, _ = wallpapers.list_items(ROOT)
        animated = [it for it in items if it.get("shader")]
        self.assertEqual(sorted(it["shader"] for it in animated),
                         sorted(SHADERS))
        for it in animated:
            self.assertEqual(it["folder"], "Sirius animado")
            self.assertTrue(os.path.isfile(it["path"]))


class LigacaoTest(unittest.TestCase):
    def test_config_chaves_e_padroes(self):
        cfg = read("config", "Config.qml")
        for key in ("wallpaperShader", "wallpaperAnimated",
                    "wallpaperFps", "wallpaperReactive",
                    "wallpaperIntensity"):
            self.assertIn("property", cfg)
            self.assertIn(key, cfg)
            self.assertIn('"%s"' % key, cfg)  # knownKeys
        self.assertIn("property int wallpaperFps: 30", cfg)

    def test_componente_pausa_e_consome_spectrum(self):
        qml = read("modules", "background", "AnimatedWallpaper.qml")
        self.assertIn("Spectrum.acquire()", qml)
        self.assertIn("Spectrum.release()", qml)
        self.assertIn("fullscreenActive", qml)
        self.assertIn("SessionState.locked", qml)
        self.assertIn("wallpaperFps === 60 ? 60 : 30", qml)
        self.assertIn(".frag.qsb", qml)
        for sid in SHADERS:
            self.assertIn('"%s"' % sid, qml)

    def test_agregacao_no_tick_sem_realocar_bandas(self):
        # Otimizacao de CPU sem mudar o desenho: feed() so guarda a
        # referencia, agregacao roda no tick do shader (30 ou 60 FPS),
        # arrays reusados, nada de reatribuir array de bandas a 60 Hz.
        qml = read("modules", "background", "AnimatedWallpaper.qml")
        self.assertIn("function processAudio()", qml)
        self.assertIn("root.processAudio()", qml)
        self.assertIn("_pendingParts = parts", qml)
        self.assertNotIn("bands.slice()", qml)
        self.assertNotIn("property var bands", qml)
        # Uniformes vem das bandas publicadas, mesma ordem de antes.
        self.assertIn("root.band1, root.band3, root.band5, root.band6", qml)
        self.assertIn("root.band0, root.band2, root.band4, root.band7", qml)

    def test_background_e_lock_ligados(self):
        bg = read("modules", "background", "Background.qml")
        self.assertIn("AnimatedWallpaper", bg)
        lock = read("modules", "lock", "Lock.qml")
        self.assertIn("SessionState.locked = true", lock)
        self.assertIn("SessionState.locked = false", lock)

    def test_picker_e_configuracoes(self):
        picker = read("modules", "wallpaper", "WallpaperPicker.qml")
        self.assertIn('Config.set("wallpaperShader", currentItem.shader',
                      picker)
        settings = read("modules", "settings", "SettingsContent.qml")
        for key in ("wallpaperAnimated", "wallpaperFps",
                    "wallpaperReactive", "wallpaperIntensity"):
            self.assertIn(key, settings)

    def test_i18n_oito_idiomas(self):
        src = read("config", "I18n.qml")
        for lang in ("en", "es", "fr", "de", "it", "ja", "zh"):
            line = next(l for l in src.split("\n")
                        if l.strip().startswith('"%s":' % lang))
            for s in ("Wallpaper animado", "Reagir à música",
                      "Quadros por segundo", "Intensidade da reação"):
                self.assertIn(json.dumps(s, ensure_ascii=False), line,
                              (lang, s))


if __name__ == "__main__":
    unittest.main()
