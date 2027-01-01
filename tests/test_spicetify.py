import importlib.util
import json
import os
import pathlib
import tempfile
import unittest

SHELL = pathlib.Path(__file__).resolve().parent.parent


def load():
    spec = importlib.util.spec_from_file_location(
        "sirius_spicetify", SHELL / "scripts" / "spicetify.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class SpicetifyThemeTest(unittest.TestCase):
    def test_css_placeholders_all_replaced_by_generate(self):
        css = (SHELL / "assets/spicetify/Sirius/user.css").read_text()
        for ph in ("__RADIUS__", "__RADIUS_SM__", "__ROW_PAD__",
                   "__CARD_PAD__", "__DISPLAY_FONT__", "__UI_FONT__",
                   "__BLUR__", "__GLASS__", "__EXTRAS__"):
            self.assertIn(ph, css)
        src = (SHELL / "scripts/spicetify.py").read_text()
        for ph in ("__BLUR__", "__GLASS__"):
            self.assertIn(f'replace("{ph}"', src)

    def test_live_reload_js_polls_local_css(self):
        js = (SHELL / "assets/spicetify/Sirius/theme.js").read_text()
        self.assertIn('swap("colors.css")', js)
        self.assertIn('swap("user.css")', js)
        self.assertNotIn("http://", js)
        self.assertNotIn("https://", js)

    def test_installed_themes_lists_own_and_personal(self):
        mod = load()
        with tempfile.TemporaryDirectory() as td:
            themes = pathlib.Path(td) / "Themes"
            (themes / "Sirius").mkdir(parents=True)
            (themes / "MeuTema").mkdir()
            (themes / "MeuTema" / "color.ini").write_text(
                "[Dark]\nmain = 121212\n\n[Light]\nmain = ffffff\n")
            mod.SPICE = td
            found = {t["id"]: t for t in mod.installed_themes()}
        self.assertEqual(found["sirius"]["name"], "Sirius Editorial")
        self.assertEqual(found["MeuTema"]["schemes"], ["Dark", "Light"])

    def test_accent_and_tone_adjustments(self):
        mod = load()
        with tempfile.TemporaryDirectory() as td:
            mod.THEME_DIR = td
            scheme = mod.generate({
                "themeSource": "preset", "themePreset": "sirius-noite",
                "sysSpicetifyAccent": "rosa", "sysSpicetifyTone": "preto",
                "sysSpicetifyMaterial": "solido"})
            css = pathlib.Path(td, "user.css").read_text()
        self.assertEqual(scheme["button"], "#ffb0d1")
        self.assertEqual(scheme["main"], "#030308")
        self.assertIn("--sirius-blur: none;", css)
        import re
        self.assertIsNone(re.search(r"__[A-Z_]+__", css))

    def test_apply_never_restarts_spotify(self):
        src = (SHELL / "scripts/spicetify.py").read_text()
        self.assertIn('"spicetify", "apply", "-n"', src)
        self.assertIn('"spicetify", "refresh", "-n"', src)
        self.assertNotIn('"spicetify", "restart"', src)

    def test_home_header_and_encore_vars_follow_palette(self):
        css = (SHELL / "assets/spicetify/Sirius/user.css").read_text()
        # cabecalho novo da home: fundo inline tingido pelo conteudo
        self.assertIn('[data-testid="home-page"] div[style*="background-color"]', css)
        # variaveis Encore forcadas para a paleta em todo elemento
        for var in ("--background-base: var(--spice-main)",
                    "--background-elevated-base: var(--spice-main-elevated)",
                    "--background-tinted-base: var(--sirius-accent-soft)",
                    "--essential-positive: var(--spice-button)"):
            self.assertIn(var, css)

if __name__ == "__main__":
    unittest.main()
