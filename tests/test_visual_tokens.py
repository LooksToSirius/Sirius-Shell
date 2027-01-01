"""Tokens visuais expostos (auditoria de menus, P0 item 4):
densidade/espacamento, raios por superficie, larguras com teto
pela tela, velocidade de animacao global e abrir/fechar, escala
de icone, cores por papel seguindo a paleta, sombra e borda do
painel. Padrao de cada token e o valor fechado de antes: quem
nao mexer nao ve mudanca."""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


CONFIG = read("config/Config.qml")
DESIGN = read("theme/Design.qml")
MOTION = read("theme/Motion.qml")
THEME = read("theme/Theme.qml")
SETTINGS = read("modules/settings/SettingsContent.qml")
CATALOG = read("services/SettingsCatalog.qml")
PANEL = read("modules/panel/Panel.qml")
SURFACE = read("components/SiriusSurface.qml")


class PadroesIguaisAosDeSempre(unittest.TestCase):
    def test_defaults_no_config(self):
        for decl in ('property string density: "normal"',
                     "property int spacingScale: 100",
                     "property int cardRadius: 18",
                     "property int panelWidth: 1060",
                     "property int panelWidthHome: 1320",
                     "property int compactWidth: 540",
                     "property int animSpeed: 100",
                     "property int animEnterSpeed: 100",
                     "property int animExitSpeed: 100",
                     "property int iconScale: 100",
                     "property var roleColors: ({})",
                     "property bool shadowEnabled: true",
                     "property int shadowSize: 30",
                     "property int shadowOffset: 12",
                     "property int panelBorderWidth: 1",
                     'property string panelBorderColor: ""',
                     "property int panelRadius: 24"):
            self.assertIn(decl, CONFIG)

    def test_chaves_persistem(self):
        for key in ("density", "spacingScale", "cardRadius",
                    "panelWidth", "panelWidthHome", "compactWidth",
                    "animSpeed", "animEnterSpeed", "animExitSpeed",
                    "iconScale", "roleColors", "shadowEnabled",
                    "shadowSize", "shadowOffset", "panelBorderWidth",
                    "panelBorderColor"):
            self.assertIn('"%s"' % key, CONFIG)

    def test_grade_normal_e_fator_um(self):
        self.assertIn('Config.density === "compacta" ? 0.85', DESIGN)
        self.assertIn('Config.density === "confortavel" ? 1.15', DESIGN)
        self.assertIn("function sp(v)", DESIGN)
        self.assertIn("readonly property int space8: sp(8)", DESIGN)
        self.assertIn("readonly property int panelPad: sp(22)", DESIGN)
        self.assertIn("readonly property int rowH: sp(48)", DESIGN)


class TokensLigadosNaShell(unittest.TestCase):
    def test_raios_e_larguras(self):
        self.assertIn("radiusLg: Config.cardRadius", DESIGN)
        self.assertIn("radiusXl: Config.panelRadius", DESIGN)
        self.assertIn("widthPanel: Config.panelWidth", DESIGN)
        self.assertIn("widthCompact: Config.compactWidth", DESIGN)
        # teto pela tela continua no Panel
        self.assertIn("compact ? Design.widthCompact", PANEL)
        self.assertIn("screenW - Design.space24 * 2", PANEL)

    def test_animacao_global_e_abrir_fechar(self):
        self.assertIn("Config.animSpeed", MOTION)
        self.assertIn("enter: dur(t.enter, enterFactor)", MOTION)
        self.assertIn("exit: dur(t.exit, exitFactor)", MOTION)
        # desligada continua instantanea em qualquer velocidade
        self.assertIn("return v <= 0 ? 0", MOTION)

    def test_icone_escala(self):
        self.assertIn("Config.iconScale", DESIGN)
        self.assertIn("icon: Math.round(14 * Config.fontScale * iconFactor)",
                      DESIGN)

    def test_cores_por_papel_seguem_paleta(self):
        for role in ("error", "success", "warning", "border", "hover",
                     "selection", "textSecondary", "card"):
            self.assertIn('"%s"' % role, SETTINGS)
        self.assertIn('muted: role("textSecondary") || Theme.textVariant',
                      DESIGN)
        self.assertIn('danger: role("error") || Theme.error', DESIGN)
        self.assertIn("roleColors || {}).error", THEME)
        # hover/selecao/borda/card como veu, nao bloco solido
        self.assertIn('veilColor(role("hover"), 0.09)', DESIGN)
        self.assertIn('veilColor(role("border"), 0.11)', DESIGN)
        self.assertIn('veilColor(role("card"), 0.055)', DESIGN)

    def test_sombra_e_borda_na_superficie(self):
        self.assertIn("shadowBlur: Config.shadowSize", DESIGN)
        self.assertIn("shadowOffsetY: Config.shadowOffset", DESIGN)
        self.assertIn("shadow && Design.shadowEnabled", SURFACE)
        self.assertIn("border.width: Design.panelBorderWidth", SURFACE)
        self.assertIn("border.color: Design.panelBorderColor", SURFACE)


class UiERestaurarPorGrupo(unittest.TestCase):
    def test_secao_e_grupos(self):
        self.assertIn('{ id: "tokens", cat: "aparencia"', CATALOG)
        self.assertIn('Section { sid: "tokens"', SETTINGS)
        for group in ("density", "radius", "width", "animation",
                      "icon", "colors", "shadow"):
            self.assertIn('resetVisualGroup("%s")' % group, SETTINGS)
            self.assertIn('group === "%s"' % group, CONFIG)
        self.assertIn("function setRoleColor(key, value)", CONFIG)
        # raio da capsula usa a mesma chave da barra, sem duplicar estado
        self.assertIn('Config.setBarOpt("radius"', SETTINGS)

    def test_i18n_paridade_nas_strings_novas(self):
        text = read("config/I18n.qml")
        dec = json.JSONDecoder()
        dicts = {}
        for lang in ("en", "es", "fr", "de", "it", "ja", "zh"):
            marker = '"%s": {' % lang
            i = text.index(marker) + len(marker) - 1
            dicts[lang], _ = dec.raw_decode(text[i:])
        for src in ("Tokens visuais", "Densidade e espaçamento",
                    "Compacta", "Confortável", "Raio do card",
                    "Menu compacto", "Velocidade ao abrir",
                    "Velocidade ao fechar", "Escala dos ícones",
                    "Cores por papel", "Erro", "Sucesso", "Aviso",
                    "Texto secundário", "Fundo do card",
                    "Seguir a paleta", "Sombra dos painéis",
                    "Deslocamento da sombra",
                    "Restaurar padrão deste grupo"):
            for lang, d in dicts.items():
                self.assertIn(src, d, "%s sem %r" % (lang, src))
                self.assertTrue(d[src].strip())


if __name__ == "__main__":
    unittest.main()
