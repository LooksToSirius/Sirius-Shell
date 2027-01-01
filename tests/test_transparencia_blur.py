import importlib.util, pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parent.parent
def read(p): return (ROOT/p).read_text(encoding="utf-8")

class TransparenciaBlur(unittest.TestCase):
    def test_conservative_defaults_and_legacy_migration(self):
        c = read("config/Config.qml")
        # Legado: material vazio deriva do panelGlass, visual antigo
        # nao muda; escopo padrao e o comportamento de sempre.
        self.assertIn('property string panelMaterial: ""', c)
        self.assertIn('property string panelBlurScope: "ambos"', c)
        self.assertIn('(panelGlass ? "vidro" : "translucido")', c)
        self.assertIn('property string sysBlurVariant: "kawase"', c)
        self.assertIn("property int sysBlurSize: 2", c)
        self.assertIn("property int sysBlurPasses: 2", c)
        for key in ["panelMaterial", "panelBlurScope", "sysBlurVariant",
                    "sysBlurNoise", "sysBlurContrast", "sysBlurBrightness",
                    "sysBlurVibrancy", "sysBlurVibrancyDarkness",
                    "sysBlurIgnoreAlpha", "sysBlurXray", "sysBlurPopups",
                    "sysBlurSpecial", "sysBlurProportional"]:
            self.assertIn(f'"{key}"', c, key)  # persiste (knownKeys)

    def test_all_materials_and_hyprland_variants(self):
        c = read("config/Config.qml"); s = read("modules/settings/SettingsContent.qml")
        for mat in ["opaco", "mica", "translucido", "vidro", "tingido",
                    "acrilico", "aurora", "gotas", "fluido", "geada",
                    "nevoa", "miragem", "prisma", "ondulacao", "agua"]:
            self.assertIn(f'id:"{mat}"', s, mat)
        for var in ["acrylic", "aurora", "drops", "fluid_jar", "frost",
                    "haze", "heat_shimmer", "prism", "ripple", "water"]:
            self.assertIn(f'"{var}"', c, var)
        self.assertIn("Config.setPanelMaterial(id)", s)

    def test_opaque_and_mica_skip_blur_scope_controls_namespace(self):
        c = read("config/Config.qml"); b = read("modules/bar/Bar.qml")
        self.assertIn('panelMaterialEffective !== "opaco"', c)
        self.assertIn('panelMaterialEffective !== "mica"', c)
        self.assertIn('panelBlurScope !== "barra"', c)
        self.assertIn("Config.barBlurActive ?", b)
        self.assertIn('"siriusnoblur:bar"', b)
        # opacidade: opaco 1, mica quase opaca, vidro teto 0.72
        self.assertIn('panelMaterialEffective === "opaco" ? 1', c)
        self.assertIn("Math.max(panelOpacity, 0.94)", c)
        self.assertIn("Math.min(panelOpacity, 0.72)", c)

    def test_tint_materials_mix_palette_primary(self):
        t = read("theme/Theme.qml")
        self.assertIn("panelTintAmount", t)
        self.assertIn('"tingido" ? 0.16', t)
        self.assertIn('"mica" ? 0.10', t)
        self.assertIn('"acrilico" ? 0.08', t)

    def test_system_py_blur_block_whitelist_and_clamps(self):
        spec = importlib.util.spec_from_file_location(
            "system", ROOT/"scripts/system.py")
        m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
        self.assertEqual(m.blur_variant({}), "kawase")
        self.assertEqual(m.blur_variant({"sysBlurVariant": "acrylic"}), "acrylic")
        self.assertEqual(m.blur_variant({"sysBlurVariant": "gaussian"}), "kawase")
        self.assertEqual(m.clamp(5, 0, 1), 1)
        self.assertEqual(m.clamp("x", 0, 1), 0)
        src = read("scripts/system.py")
        for field in ["variant =", "noise =", "contrast =", "brightness =",
                      "vibrancy =", "vibrancy_darkness =", "xray =",
                      "popups =", "special =", "proportional =",
                      "use_shader_blur_blend", "ignore_alpha ="]:
            self.assertIn(field, src, field)

    def test_settings_rows_and_i18n(self):
        s = read("modules/settings/SettingsContent.qml"); i = read("config/I18n.qml")
        for key in ["Material dos menus", "Opaco", "Mica", "Translúcido",
                    "Vidro fosco", "Tingido", "Acrílico", "Aurora",
                    "Gotas", "Fluido", "Geada", "Névoa", "Miragem",
                    "Ondulação", "Água", "Blur atrás de", "Menus e barra",
                    "Só menus", "Só barra", "Ruído do blur",
                    "Contraste do blur", "Brilho do blur",
                    "Saturação do blur", "Saturação nas áreas escuras",
                    "Limiar de alfa do blur",
                    "Blur enxerga através das janelas", "Blur nos popups",
                    "Blur proporcional", "Blur no workspace especial"]:
            self.assertIn(f'I18n.tr("{key}")', s, key)
            self.assertEqual(i.count(f'"{key}":'), 7, key)

if __name__ == "__main__": unittest.main()
