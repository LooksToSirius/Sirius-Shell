"""Artes ASCII do fastfetch: repositorio embutido pronto (MIT),
upload proprio, sincronizacao e cores da paleta.

A regra do autor: nao criar arte, usar as prontas do repositorio
oficial do fastfetch. Estes testes travam a licenca/atribuicao, a
mescla sem destruir o config.jsonc dele e o sorteio por glob.
"""
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load():
    spec = importlib.util.spec_from_file_location(
        "fastfetch", ROOT / "scripts/fastfetch.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


ff = load()
PINK = {"themeSource": "custom",
        "customColors": {"primary": "#feb0d1", "background": "#191114",
                         "surface": "#211a1e", "text": "#eedfe3",
                         "accent": "#f2bb98"}}


class BundledArtTest(unittest.TestCase):
    def test_repositorio_embutido_e_grande(self):
        arts = ff.collect()
        # Sincronizada vence a embutida no catalogo, entao conta
        # pelo diretorio embutido, nao pela fonte do catalogo.
        self.assertGreaterEqual(
            len(list((ROOT / "assets/fastfetch-art/distro")
                     .glob("*.txt"))), 500)
        self.assertGreaterEqual(len(arts), 500)
        self.assertIn("distro:arch", arts)
        self.assertIn("distro:arch_small", arts)
        self.assertEqual(arts["distro:arch_small"]["cat"], "pequena")

    def test_licenca_e_creditos_acompanham(self):
        base = ROOT / "assets/fastfetch-art"
        credits = (base / "CREDITS.md").read_text(encoding="utf-8")
        self.assertIn("fastfetch-cli/fastfetch", credits)
        self.assertIn("MIT", credits)
        license_text = (base / "LICENSE-fastfetch.txt").read_text(
            encoding="utf-8")
        self.assertIn("MIT License", license_text)
        self.assertIn("Carter Li", license_text)

    def test_preview_sem_placeholder(self):
        art = ff.find("distro:arch_small")
        text = ff.preview_text(art)
        self.assertIn("/\\", text)
        self.assertNotIn("$1", text)
        self.assertNotIn("$2", text)


class ApplyTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.old = (ff.FF_DIR, ff.DATA_DIR, ff.USER_DIR, ff.SYNC_DIR,
                    ff.RANDOM_DIR, ff.CONFIG, ff.SETTINGS)
        ff.FF_DIR = str(base / "config")
        ff.DATA_DIR = str(base / "data")
        ff.USER_DIR = str(base / "data/user")
        ff.SYNC_DIR = str(base / "data/synced")
        ff.RANDOM_DIR = str(base / "config/sirius-art-random")
        ff.CONFIG = str(base / "config/config.jsonc")
        ff.SETTINGS = str(base / "settings.json")
        Path(ff.SETTINGS).write_text(json.dumps(PINK))
        os.makedirs(ff.FF_DIR)
        Path(ff.CONFIG).write_text(
            '{\n  // config do usuario\n'
            '  "logo": {"type": "builtin", "source": "arch",\n'
            '           "padding": {"top": 1, "left": 2}},\n'
            '  "display": {"separator": "  "},\n'
            '  "modules": ["title", "os",],\n}\n')

    def tearDown(self):
        (ff.FF_DIR, ff.DATA_DIR, ff.USER_DIR, ff.SYNC_DIR,
         ff.RANDOM_DIR, ff.CONFIG, ff.SETTINGS) = self.old
        self.tmp.cleanup()

    def config(self):
        return json.loads(Path(ff.CONFIG).read_text())

    def test_aplica_com_paleta_e_preserva_o_resto(self):
        r = ff.apply_art("distro:arch", "paleta")
        self.assertTrue(r["ok"], r)
        data = self.config()
        self.assertEqual(data["logo"]["type"], "file")
        self.assertTrue(data["logo"]["source"].endswith("/arch.txt"))
        self.assertEqual(data["logo"]["color"]["1"], "#feb0d1")
        self.assertEqual(data["logo"]["padding"]["left"], 2)
        self.assertEqual(data["modules"], ["title", "os"])
        self.assertEqual(data["display"]["separator"], "  ")
        self.assertEqual(data["display"]["color"]["keys"], "#feb0d1")
        original = Path(ff.CONFIG + ".sirius-original").read_text()
        self.assertIn("config do usuario", original)

    def test_cores_da_distro_usa_builtin_sem_override(self):
        r = ff.apply_art("distro:debian", "distro")
        self.assertTrue(r["ok"], r)
        logo = self.config()["logo"]
        self.assertEqual(logo, {"padding": {"top": 1, "left": 2},
                                "type": "builtin",
                                "source": "debian"})

    def test_mono_e_sem_logo(self):
        ff.apply_art("distro:arch_small", "mono")
        colors = self.config()["logo"]["color"]
        self.assertEqual(set(colors.values()), {"#feb0d1"})
        ff.apply_art("none", "paleta")
        self.assertEqual(self.config()["logo"]["type"], "none")
        self.assertNotIn("color", self.config()["logo"])

    def test_config_ilegivel_nao_e_sobrescrito(self):
        Path(ff.CONFIG).write_text("{quebrado")
        r = ff.apply_art("distro:arch", "paleta")
        self.assertFalse(r["ok"])
        self.assertEqual(Path(ff.CONFIG).read_text(), "{quebrado")

    def test_upload_e_remocao_so_da_propria(self):
        src = Path(self.tmp.name) / "Minha Arte!.txt"
        src.write_text("$1Oi $2mundo\n")
        import io
        from contextlib import redirect_stdout
        out = io.StringIO()
        with redirect_stdout(out):
            ff.cmd_upload(str(src))
        r = json.loads(out.getvalue())
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["id"], "user:minha-arte")
        self.assertIn("user:minha-arte", ff.collect())
        with redirect_stdout(io.StringIO()) as out2:
            ff.cmd_remove("distro:arch")
        self.assertFalse(json.loads(out2.getvalue())["ok"])
        self.assertIn("distro:arch", ff.collect())

    def test_upload_recusa_formato_e_tamanho(self):
        import io
        from contextlib import redirect_stdout
        src = Path(self.tmp.name) / "arte.exe"
        src.write_bytes(b"MZ")
        out = io.StringIO()
        with redirect_stdout(out):
            ff.cmd_upload(str(src))
        self.assertFalse(json.loads(out.getvalue())["ok"])

    def test_apply_current_sem_arte_recolore_o_logo_existente(self):
        # Caso do autor: wallpaper rosa, tema Sirius no terminal,
        # nenhuma arte escolhida na galeria. O logo builtin do Arch
        # ficava ciano e as chaves no magenta generico porque a
        # sincronizacao pulava quem nao tinha arte.
        settings = {**PINK, "sysTermTheme": "sirius",
                    "sysFastfetchColor": "paleta"}
        Path(ff.SETTINGS).write_text(json.dumps(settings))
        r = ff.apply_current()
        self.assertTrue(r["ok"], r)
        self.assertNotIn("skipped", r)
        data = self.config()
        # desenho preservado, cores da paleta por cima
        self.assertEqual(data["logo"]["type"], "builtin")
        self.assertEqual(data["logo"]["source"], "arch")
        self.assertEqual(data["logo"]["color"]["1"], "#feb0d1")
        self.assertEqual(data["logo"]["padding"]["left"], 2)
        self.assertEqual(data["display"]["color"]["keys"], "#feb0d1")
        self.assertEqual(data["display"]["color"]["title"], "#feb0d1")
        self.assertEqual(data["modules"], ["title", "os"])

    def test_apply_current_sem_tema_sirius_nao_mexe(self):
        antes = Path(ff.CONFIG).read_text()
        r = ff.apply_current()
        self.assertTrue(r.get("skipped"), r)
        self.assertEqual(Path(ff.CONFIG).read_text(), antes)
        settings = {**PINK, "sysTermTheme": "sirius",
                    "sysFastfetchColor": "distro"}
        Path(ff.SETTINGS).write_text(json.dumps(settings))
        r = ff.apply_current()
        self.assertTrue(r.get("skipped"), r)
        self.assertEqual(Path(ff.CONFIG).read_text(), antes)

    def test_aleatoria_usa_glob_com_todas(self):
        r = ff.apply_random("paleta")
        self.assertTrue(r["ok"], r)
        self.assertGreaterEqual(r["count"], 500)
        logo = self.config()["logo"]
        self.assertTrue(logo["source"].endswith("/*.txt"))
        self.assertEqual(logo["color"]["1"], "#feb0d1")
        links = os.listdir(ff.RANDOM_DIR)
        self.assertEqual(len(links), r["count"])


class UiWiringTest(unittest.TestCase):
    def test_configuracoes_e_persistencia(self):
        settings = (ROOT / "modules/settings/SettingsContent.qml") \
            .read_text(encoding="utf-8")
        self.assertIn('I18n.tr("Arte do fastfetch")', settings)
        self.assertIn("scripts/fastfetch.py", settings)
        self.assertIn("ffUploadPicker", settings)
        config = (ROOT / "config/Config.qml").read_text(
            encoding="utf-8")
        for key in ("sysFastfetchArt", "sysFastfetchColor",
                    "sysFastfetchRandom"):
            self.assertIn("property", config)
            self.assertIn(key, config)
            # persistido: aparece na lista de chaves gravadas
            self.assertGreaterEqual(config.count(key), 2, key)

    def test_paleta_nova_reaplica(self):
        # Paleta nova sincroniza pelo processo unico theme-sync,
        # que reaplica o fastfetch inclusive sem arte escolhida
        # quando o terminal usa o tema Sirius.
        theme = (ROOT / "theme/Theme.qml").read_text(encoding="utf-8")
        self.assertIn("scripts/theme-sync.py", theme)
        sync = (ROOT / "scripts/theme-sync.py").read_text(
            encoding="utf-8")
        self.assertIn("apply_current", sync)
        self.assertIn('c.get("sysTermTheme") == "sirius"', sync)


if __name__ == "__main__":
    unittest.main()
