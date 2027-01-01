"""Boas-vindas como personalizacao inicial (2027-01-01): o usuario
sai do assistente com a shell mais ou menos personalizada, sem
interrogatorio. Cada passo escreve nas mesmas chaves das
configuracoes, concluir/pular grava welcomeDone e o botao nas
configuracoes reabre. Icones da area de trabalho usam a chave
simples desktopIconsEnabled (a frente dos icones le so esse bool).
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


WELCOME = read("modules/welcome/Welcome.qml")
CONFIG = read("config/Config.qml")
SETTINGS = read("modules/settings/SettingsContent.qml")


class PassosDoAssistente(unittest.TestCase):
    def test_sete_passos_na_ordem(self):
        self.assertIn("stepCount: 7", WELCOME)
        for title in ("Boas-vindas", "Tema e wallpaper",
                      "Barra e analisador", "Área de trabalho e sons",
                      "Terminal e aplicativos", "Teclado e atalhos",
                      "Resumo"):
            self.assertIn(title, WELCOME)
        for step in range(7):
            self.assertIn("visible: root.step === %d" % step, WELCOME)

    def test_cada_escolha_aplica_na_hora(self):
        # Mesmos setters/chaves das configuracoes, nada de estado
        # proprio do assistente pra aplicar depois.
        for key in ('Config.set("language", id)',
                    'Config.set("mode", id)',
                    'Config.set("themeSource", id)',
                    'Config.set("themePreset", id)',
                    'Config.set("wallpaper", item.path)',
                    'Config.setPanelMaterial(id)',
                    'Config.set("panelOpacity", v)',
                    'Config.set("animationStyle", id)',
                    "Config.setBarStyle(id)",
                    'Config.set("barAutohide", id)',
                    'Config.set("analyzerEnabled"',
                    'Config.set("analyzerStyle", id)',
                    'Config.set("analyzerFps"',
                    'Config.set("desktopIconsEnabled"',
                    'Config.set("desktopEnabled"',
                    'Config.set("desktopStyle", id)',
                    'Config.set("soundProfile", id)',
                    'Config.set("soundVolume"',
                    "Wallpaper.set(item.path)",
                    "Sounds.preview("):
            self.assertIn(key, WELCOME, key)

    def test_wallpaper_cai_pros_embutidos(self):
        self.assertIn('"--bundled"', WELCOME)
        self.assertIn("wallpapersBundledTried", WELCOME)
        # Escolher wallpaper no assistente = paleta vindo dele.
        self.assertIn('Config.set("themeSource", "wallpaper")', WELCOME)

    def test_previas_reusadas(self):
        self.assertIn('ThemePreview { mode: "shell"', WELCOME)
        self.assertIn('ThemePreview { mode: "analyzer"', WELCOME)
        self.assertIn("BarPreview", WELCOME)


class MarcadorWelcomeDone(unittest.TestCase):
    def test_padrao_e_persistencia(self):
        self.assertIn("property bool welcomeDone: false", CONFIG)
        known = CONFIG.split("knownKeys:", 1)[1].split("]", 1)[0]
        self.assertIn('"welcomeDone"', known)

    def test_concluir_e_pular_gravam_x_nao(self):
        self.assertIn('Config.set("welcomeDone", true)', WELCOME)
        # Pular e concluir passam pelo mesmo finish().
        self.assertIn("onTapped: root.finish(false)", WELCOME)
        # X so dispensa na sessao.
        self.assertIn("function dismiss() { dismissed = true; open = false }",
                      WELCOME)
        # Primeira subida sem marcador abre; com marcador, nao.
        self.assertIn("if (!Config.welcomeDone && !root.dismissed",
                      WELCOME)

    def test_botao_nas_configuracoes_reabre(self):
        self.assertIn("root.welcomeRequested()", SETTINGS)
        self.assertIn("tema e wallpaper, barra e analisador", SETTINGS)


class IconesAreaDeTrabalho(unittest.TestCase):
    def test_chave_simples_padrao_conservador(self):
        self.assertIn("property bool desktopIconsEnabled: false", CONFIG)
        known = CONFIG.split("knownKeys:", 1)[1].split("]", 1)[0]
        self.assertIn('"desktopIconsEnabled"', known)

    def test_mudavel_depois_nas_configuracoes(self):
        self.assertIn('Config.set("desktopIconsEnabled", '
                      '!Config.desktopIconsEnabled)', SETTINGS)


class TextoAtualizado(unittest.TestCase):
    def test_sem_dock_nem_logo_launcher(self):
        self.assertNotIn("dock", WELCOME.lower())
        self.assertIn("logo da distro abre o menu de início", WELCOME)
        self.assertNotIn("abre o launcher", WELCOME)

    def test_resumo_cobre_as_escolhas_novas(self):
        for label in ("Wallpaper", "Material dos menus", "Animações",
                      "Ícones da área de trabalho",
                      "Widgets no desktop", "Perfil de sons"):
            self.assertIn(label, WELCOME)


if __name__ == "__main__":
    unittest.main()
