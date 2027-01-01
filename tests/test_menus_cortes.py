"""Cortes e fusoes da auditoria de menus (2027-01-01): nenhuma
opcao some, so muda de lugar; nome antigo de secao abre a casa
nova; settings antigo migra sem quebrar."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


SETTINGS = read("modules/settings/SettingsContent.qml")
PANEL = read("modules/panel/Panel.qml")
BAR = read("modules/bar/Bar.qml")
CONFIG = read("config/Config.qml")
NOTIF = read("modules/notifications/Notifications.qml")
DESKTOP = read("modules/desktop/Desktop.qml")
WIDGET = read("modules/desktop/DesktopWidget.qml")
WELCOME = read("modules/welcome/Welcome.qml")


class CentralUnica(unittest.TestCase):
    def test_notifications_so_toast_e_historico(self):
        self.assertNotIn("centerWin", NOTIF)
        self.assertNotIn("MorphSurface", NOTIF)
        self.assertIn("signal requestOpenHistory()", NOTIF)
        self.assertIn("history", NOTIF)

    def test_aba_do_menu_com_busca_agrupamento_acoes(self):
        self.assertIn("Buscar no histórico…", PANEL)
        self.assertIn("notifGroupList()", PANEL)
        self.assertIn("clearNotificationGroup", PANEL)
        self.assertIn("modelData.invoke()", PANEL)
        self.assertIn('case "notifications": panel.toggle("notifications")', BAR)


class WelcomeAtualizado(unittest.TestCase):
    def test_sem_estilos_mortos_nem_logo_launcher(self):
        for dead in ("Píer é baixa", "Prisma é vidro", "Véu quase some",
                     "Sintonia mostra", "logo da distro abre o launcher"):
            self.assertNotIn(dead, WELCOME)
        self.assertIn("logo da distro abre o menu de início", WELCOME)
        self.assertIn("A dock é a Base", WELCOME)


class SecoesFundidas(unittest.TestCase):
    def test_secoes_removidas_da_sidebar(self):
        for sid in ("transparencia", "animacoes", "idioma", "programacao"):
            self.assertNotIn('Section { sid: "%s"' % sid, SETTINGS)
            self.assertNotIn('{ id: "%s", cat:' % sid, SETTINGS)

    def test_opcoes_preservadas_nas_casas_novas(self):
        # Transparencia -> Paineis (Menus / Janelas e apps)
        for key in ("Menus", "Janelas e apps", "sysAppsOpacity",
                    "sysBlurSize", "sysShadows", "setAppOpacity",
                    "panelOpacity", "panelGlass"):
            self.assertIn(key, SETTINGS)
        # Animacoes -> Paineis; Idioma -> Geral
        self.assertIn("animationStyle", SETTINGS)
        self.assertIn('Config.set("language", id)', SETTINGS)
        # Programacao -> Terminal (editor segue em Aplicativos)
        for key in ("sysMonoFont", "sysNvimTransparent", "gitName",
                    "sysDefaultEditor"):
            self.assertIn(key, SETTINGS)

    def test_nome_antigo_abre_casa_nova(self):
        for old, new in (("transparencia", "paineis"),
                         ("animacoes", "paineis"),
                         ("idioma", "sistema"),
                         ("programacao", "terminal")):
            self.assertIn('"%s": "%s"' % (old, new), BAR)
            self.assertIn('"%s": "cfg:%s"' % (old, new), PANEL)


class OpcionaisRecolhidas(unittest.TestCase):
    def test_interruptores_e_conteudo_condicional(self):
        self.assertIn("visible: Config.dockEnabled", SETTINGS)
        self.assertIn("musicSectionEnabled", SETTINGS)
        self.assertIn("gamesSectionEnabled", SETTINGS)
        self.assertIn("visible: Config.musicSectionEnabled", SETTINGS)
        self.assertIn("visible: Config.gamesSectionEnabled", SETTINGS)

    def test_migracao_settings_antigo_ligado_novo_desligado(self):
        self.assertIn("property bool musicSectionEnabled: false", CONFIG)
        self.assertIn("property bool gamesSectionEnabled: false", CONFIG)
        self.assertIn("migrateOptionalSections", CONFIG)
        self.assertIn('"musicSectionEnabled","gamesSectionEnabled"', CONFIG)


class MidiaResumo(unittest.TestCase):
    def test_resumo_com_abrir_player_sem_transporte_completo(self):
        media = PANEL[PANEL.index('// MIDIA'):PANEL.index('// AUDIO')]
        self.assertIn("Abrir player", media)
        self.assertIn("openPlayerRequested()", media)
        self.assertIn("togglePlaying()", media)
        for gone in ("shuffle", "loopState", "seekArea",
                     "Volume do player"):
            self.assertNotIn(gone, media)
        self.assertIn("onOpenPlayerRequested", BAR)


class DesktopEnfeiteEModos(unittest.TestCase):
    def test_cmatrix_pipes_na_categoria_enfeite(self):
        self.assertIn('cat: "enfeite"', DESKTOP)
        self.assertIn("go-add-enfeite", DESKTOP)
        self.assertIn('c.cat !== "enfeite"', DESKTOP)

    def test_sistema_modos_tiles_fetch_htop(self):
        self.assertNotIn('type: "fetch"', DESKTOP)
        self.assertNotIn('type: "htop"', DESKTOP)
        self.assertIn('root.mode === "fetch" ? fetchComp', WIDGET)
        self.assertIn('root.mode === "htop" ? htopComp', WIDGET)
        self.assertIn("go-widget-mode", DESKTOP)
        self.assertIn("migrateSystemWidgetModes", CONFIG)


if __name__ == "__main__":
    unittest.main()
