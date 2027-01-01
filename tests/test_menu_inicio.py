"""Menu de inicio: perfil generico, logo vinculado, sem dado do autor."""
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "profile", ROOT / "scripts" / "profile.py")
profile = importlib.util.module_from_spec(spec)
spec.loader.exec_module(profile)


class ProfileScriptTest(unittest.TestCase):
    def test_os_release(self):
        text = 'NAME="Arch Linux"\nPRETTY_NAME="Arch Linux"\n'
        self.assertEqual(profile.parse_os_release(text), "Arch Linux")
        self.assertEqual(profile.parse_os_release('NAME="Debian"\n'), "Debian")
        self.assertEqual(profile.parse_os_release(""), "")

    def test_display_name(self):
        self.assertEqual(profile.display_name("Maria Silva,,,", "maria"),
                         "Maria Silva")
        self.assertEqual(profile.display_name("", "maria"), "maria")
        self.assertEqual(profile.display_name(None, ""), "")

    def test_avatar_configured_wins_and_fallback(self):
        exists = lambda p: p in ("/home/x/foto.png", "/home/x/.face")
        self.assertEqual(
            profile.resolve_avatar("/home/x", "/home/x/foto.png", exists),
            "/home/x/foto.png")
        self.assertEqual(
            profile.resolve_avatar("/home/x", "/nada.png", exists),
            "/home/x/.face")
        self.assertEqual(
            profile.resolve_avatar("/home/x", "", lambda p: False), "")

    def test_uptime(self):
        self.assertEqual(profile.uptime_seconds("18732.44 70000.1"), 18732)
        self.assertEqual(profile.uptime_seconds("lixo"), 0)


class WiringTest(unittest.TestCase):
    def read(self, rel):
        return (ROOT / rel).read_text(encoding="utf-8")

    def test_logo_opens_start_menu_not_launcher(self):
        config = self.read("config/Config.qml")
        # Padroes de acao moram no modelo puro widgetopts.js.
        opts = self.read("config/widgetopts.js")
        self.assertIn('logo: { left: "startmenu"', opts)
        bar = self.read("modules/bar/Bar.qml")
        self.assertIn('case "startmenu": panel.toggle("home")', bar)
        # O clique da capsula passa por runAction, nao so openOnly:
        # sem este case a acao padrao era clique morto.
        self.assertIn('case "startmenu": openOnly("startmenu")', bar)
        # Settings antigo logo->launcher migra uma vez; depois a
        # escolha da pessoa volta a valer.
        self.assertIn("migrateLegacyLogoAction", config)
        self.assertIn("startMenuLogoMigrated", config)
        self.assertIn('next.logo.actions.left = "startmenu"', config)
        # Tooltip preso na janela e logo sem escala de hover.
        capsule = self.read("components/Capsule.qml")
        self.assertIn("hoverScaleEnabled", capsule)
        self.assertIn("Window.window.width", capsule)
        self.assertIn("hoverScaleEnabled: false", bar)
        # Retrato com largura propria, sem espremer a direita.
        panel = self.read("modules/panel/Panel.qml")
        self.assertIn("Design.widthPanelHome", panel)
        self.assertNotIn("Layout.preferredWidth: 500", panel)
        # Navegacao em rolagem unica: sem segmentado Menu|Cfg,
        # rotulos visiveis separando as duas listas na mesma coluna.
        self.assertNotIn("navMode", panel)
        self.assertIn('I18n.tr("Monitoramento").toUpperCase()', panel)
        self.assertNotIn('I18n.tr("Configurações").toUpperCase()', panel)
        # Tela existe uma vez so (Configuracoes); alias antigo cai nela.
        self.assertNotIn('{ id: "display"', panel)
        self.assertIn('"display": "cfg:tela"', panel)
        self.assertIn("settingsContent.categories", panel)
        # Launcher segue existindo na busca e no atalho.
        self.assertIn('case "launcher": launcher.toggle()', bar)
        self.assertIn('name: "launcher"', bar)

    def test_no_author_data_fixed(self):
        for rel in ("scripts/profile.py", "services/Profile.qml",
                    "components/ProfileAvatar.qml",
                    "components/ProfileAvatarPicker.qml",
                    "modules/panel/Panel.qml"):
            text = self.read(rel)
            for banned in ("LooksToSirius", "Rafael", "Garibaldi"):
                self.assertNotIn(banned, text, rel)

    def test_profile_config_and_settings(self):
        config = self.read("config/Config.qml")
        self.assertIn("profileDisplayName", config)
        self.assertIn("profileAvatarPath", config)
        settings = self.read("modules/settings/SettingsContent.qml")
        self.assertIn('sid: "perfil"', settings)
        self.assertIn("ProfileAvatar", settings)

    def test_header_in_home(self):
        panel = self.read("modules/panel/Panel.qml")
        self.assertIn("ProfileAvatar {", panel)
        self.assertIn("size: root.implicitWidth < 860 ? 80 : 80", panel)
        self.assertIn("Profile.displayName", panel)
        self.assertIn("Profile.machineLine", panel)


class RetratoTest(unittest.TestCase):
    def read(self, rel):
        return (ROOT / rel).read_text(encoding="utf-8")

    def test_rail_and_responsive(self):
        panel = self.read("modules/panel/Panel.qml")
        self.assertIn("INICIO Retrato", panel)
        self.assertIn("columns: root.implicitWidth < 860 ? 1 : 2", panel)
        self.assertIn("DistroLogoPicker { compact: true }", panel)
        self.assertIn("ProfileAvatarPicker { compact: true }", panel)

    def test_avatar_config_and_picker(self):
        # Avatar escolhivel, nao fundo: foto propria, inicial ou
        # variante da logo da Sirius. Logo de distro nao entra no
        # avatar; ela segue so na grade do botao de inicio. Fundo
        # do perfil limpo, sem backdrop.
        config = self.read("config/Config.qml")
        self.assertIn('property string profileAvatarMode: "photo"', config)
        self.assertIn("profileAvatarLogo", config)
        self.assertIn("profileAvatarPath", config)
        self.assertIn("avatarLogos", config)
        for variant in ("sirius-tema", "sirius-vermelho",
                        "sirius-laranja", "sirius-ambar",
                        "sirius-amarelo", "sirius-verde",
                        "sirius-azul", "sirius-violeta",
                        "sirius-rosa", "sirius-branco",
                        "sirius-preto"):
            self.assertIn(variant, config)
        picker = self.read("components/ProfileAvatarPicker.qml")
        self.assertIn("Config.avatarLogos", picker)
        self.assertNotIn("Config.logoDistros", picker)
        self.assertNotIn("Config.logoSource", picker)
        self.assertIn("SiriusLogo", picker)
        self.assertIn('"photo"', picker)
        self.assertIn('"initial"', picker)
        self.assertIn('"logo"', picker)
        self.assertIn("profileAvatarMode", picker)
        self.assertIn("profileAvatarLogo", picker)
        self.assertIn("profileAvatarPath", picker)
        profile = self.read("services/Profile.qml")
        self.assertIn("avatarMode", profile)
        self.assertIn("avatarLogo", profile)
        self.assertIn("Config.avatarLogos", profile)
        self.assertNotIn("Config.logoDistros", profile)
        # Valor antigo de distro cai para a logo do tema.
        self.assertIn('"sirius-tema"', profile)
        avatar = self.read("components/ProfileAvatar.qml")
        self.assertIn("Profile.avatarMode", avatar)
        self.assertIn("Config.avatarLogoVariant(Profile.avatarLogo)", avatar)
        self.assertIn("SiriusLogo", avatar)
        self.assertNotIn("Config.logoSource", avatar)
        self.assertIn("Profile.initial", avatar)
        # Separacao: a grade do botao de inicio segue com as
        # logos de distro, intacta.
        distro_picker = self.read("components/DistroLogoPicker.qml")
        self.assertIn("Config.logoDistros", distro_picker)
        self.assertIn("Config.logoSource", distro_picker)
        panel = self.read("modules/panel/Panel.qml")
        settings = self.read("modules/settings/SettingsContent.qml")
        self.assertNotIn("ProfileAvatarPicker", settings)  # picker so no Inicio, sem duplicar
        for text in (config, picker, profile, avatar, panel, settings):
            self.assertNotIn("Backdrop", text)
            self.assertNotIn("backdrop", text)
        self.assertFalse(
            (ROOT / "components" / "ProfileBackdropPicker.qml").exists())

    def test_no_backdrop_in_script(self):
        script = self.read("scripts/profile.py")
        self.assertNotIn("backdrop", script)
        self.assertFalse(hasattr(profile, "resolve_backdrop"))
        data = profile.collect("")
        self.assertIn("avatar", data)
        self.assertNotIn("backdrop", data)


if __name__ == "__main__":
    unittest.main()


class LogoChoiceTest(unittest.TestCase):
    def test_distro_logo_detection(self):
        self.assertEqual(profile.distro_logo_id('ID=arch\n'), "archlinux")
        self.assertEqual(profile.distro_logo_id('ID=cachyos\nID_LIKE=arch\n'),
                         "cachyos")
        self.assertEqual(profile.distro_logo_id('ID=linuxmint\nID_LIKE=ubuntu\n'),
                         "mint")
        self.assertEqual(profile.distro_logo_id('ID=desconhecida\n'), "")
        self.assertEqual(
            profile.distro_logo_id('ID=custom\nID_LIKE="debian"\n'), "debian")

    def test_logo_picker_wired_and_persisted(self):
        root = Path(__file__).resolve().parent.parent
        panel = (root / "modules/panel/Panel.qml").read_text()
        settings = (root / "modules/settings/SettingsContent.qml").read_text()
        config = (root / "config/Config.qml").read_text()
        bar = (root / "modules/bar/Bar.qml").read_text()
        self.assertIn("DistroLogoPicker", panel)
        self.assertNotIn("DistroLogoPicker", settings)  # idem
        self.assertIn('property string logoDistro: ""', config)
        self.assertIn("Profile.effectiveLogo", bar)
