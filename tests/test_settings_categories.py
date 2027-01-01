"""Configuracoes agrupadas em categorias estilo macOS/Digit:
toda secao pertence a exatamente uma categoria conhecida, a
sidebar do Panel itera categorias e a busca mostra a categoria."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class SettingsCategorias(unittest.TestCase):
    def test_toda_secao_em_uma_categoria(self):
        src = read("modules/settings/SettingsContent.qml")
        block = src.split("readonly property var categories: [")[1].split("]")[0]
        cats = re.findall(r'\{ id: "(\w+)", title:', block)
        secs = re.findall(r'\{ id: "(\w+)", cat: "(\w+)",', src)
        self.assertEqual(cats, ["aparencia", "audio", "apps",
                                "sistema"])
        self.assertEqual(len(secs), 20)
        self.assertEqual(len({sid for sid, _ in secs}), 20)
        for sid, cat in secs:
            self.assertIn(cat, cats, sid)
        # nenhuma categoria vazia
        for cat in cats:
            self.assertTrue(any(c == cat for _, c in secs), cat)

    def test_sidebar_agrupa_e_busca_mostra_categoria(self):
        panel = read("modules/panel/Panel.qml")
        self.assertIn("settingsContent.categories", panel)
        self.assertIn("settingsContent.sectionsIn(catData.id)", panel)
        self.assertIn("settingsContent.categoryTitle(sec.id)", panel)


if __name__ == "__main__":
    unittest.main()
