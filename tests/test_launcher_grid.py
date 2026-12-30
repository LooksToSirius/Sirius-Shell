"""Grade do launcher: modelData e DesktopEntry (name/icon), nao o
objeto da busca federada (title). Usar modelData.title na grade
gerava "Unable to assign [undefined] to QString" (Launcher.qml:281)
e nome vazio em cada celula."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class LauncherGrid(unittest.TestCase):
    def setUp(self):
        self.src = (ROOT / "modules/launcher/Launcher.qml").read_text(
            encoding="utf-8")
        grid = self.src.index("id: grid")
        lista = self.src.index("id: list")
        self.grade = self.src[grid:lista]
        self.lista = self.src[lista:]

    def test_grade_usa_name_do_desktop_entry(self):
        self.assertIn('text: modelData.name || ""', self.grade)
        self.assertNotIn("modelData.title", self.grade)

    def test_lista_federada_segue_com_title(self):
        self.assertIn("text: modelData.title", self.lista)


if __name__ == "__main__":
    unittest.main()
