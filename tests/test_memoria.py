"""Memoria em repouso e telemetria (2027-01-01).

A shell chegou a 576 MB de RSS com tudo instanciado fechado:
Configuracoes inteiras, sete previews, boas-vindas, overview,
tarefas e seletor de wallpaper morando na RAM. Estes testes
travam o desenho sob demanda e os cartoes CPU/RAM/GPU com
numero (o StatTile lia valor/barra por cadeia de parent e
nascia vazio), alem do nome Telemetria do menu.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class MemoriaRepouso(unittest.TestCase):
    def test_settings_so_nasce_com_secao_aberta(self):
        panel = read("modules/panel/Panel.qml")
        self.assertIn("id: settingsLoader", panel)
        self.assertIn("active: root.settingsLoaded", panel)
        self.assertIn("settingsLoaded = false", panel)
        # Sidebar/busca leem o catalogo leve, nao o conteudo pesado
        self.assertIn("SettingsCatalog.sections", panel)
        self.assertNotIn("settingsContent.sections", panel)

    def test_catalogo_e_singleton_leve(self):
        catalog = read("services/SettingsCatalog.qml")
        self.assertIn("pragma Singleton", catalog)
        self.assertIn("readonly property var sections", catalog)
        self.assertIn("SettingsCatalog",
                      read("services/qmldir"))

    def test_preview_so_na_secao_visivel(self):
        settings = read("modules/settings/SettingsContent.qml")
        self.assertEqual(settings.count("root.previewActive("), 7)
        self.assertIn("function previewActive(sid)", settings)

    def test_superficies_raras_sob_demanda(self):
        bar = read("modules/bar/Bar.qml")
        for loader in ("overviewLoader", "taskManagerLoader",
                       "wallpaperPickerLoader", "welcomeLoader"):
            self.assertIn(f"id: {loader}", bar)
            self.assertIn(f"{loader}.active = false", bar)
        self.assertNotIn("Overview { id: overview }", bar)
        self.assertNotIn("Welcome { id: welcome", bar)

    def test_wallpaper_antigo_liberado(self):
        bg = read("modules/background/Background.qml")
        self.assertIn('if (back.source !== "") back.source = ""', bg)

    def test_watchdog_devolve_paginas(self):
        wd = read("scripts/sirius-shell-watchdog.sh")
        self.assertIn("MALLOC_ARENA_MAX=2", wd)
        self.assertIn("MALLOC_TRIM_THRESHOLD_", wd)


class Telemetria(unittest.TestCase):
    def test_cartoes_leem_do_tile(self):
        panel = read("modules/panel/Panel.qml")
        self.assertIn("id: tile", panel)
        self.assertIn("text: tile.value", panel)
        self.assertIn("visible: tile.pct >= 0", panel)
        self.assertIn("tile.pct / 100", panel)

    def test_menu_chama_telemetria(self):
        panel = read("modules/panel/Panel.qml")
        self.assertIn('title: I18n.tr("Telemetria")', panel)
        self.assertIn('tooltip: I18n.tr("Telemetria")',
                      read("modules/bar/Bar.qml"))


if __name__ == "__main__":
    unittest.main()
