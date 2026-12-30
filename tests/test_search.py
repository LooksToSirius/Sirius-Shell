import importlib.util
import tempfile
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "search", Path(__file__).parent.parent / "scripts" / "search.py")
search = importlib.util.module_from_spec(spec)
spec.loader.exec_module(search)


class TestSearchFiles(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        (root / "Documentos").mkdir()
        (root / "Documentos" / "relatório-final.pdf").write_text("x")
        (root / "relatorio-rascunho.txt").write_text("x")
        (root / ".cache").mkdir()
        (root / ".cache" / "relatorio-cache").write_text("x")
        self.root = root

    def tearDown(self):
        self.tmp.cleanup()

    def test_accent_and_case_insensitive(self):
        names = [h["name"] for h in search.search_files("RELATORIO", self.root)]
        self.assertIn("relatório-final.pdf", names)
        self.assertIn("relatorio-rascunho.txt", names)

    def test_hidden_skipped_and_short_query(self):
        names = [h["name"] for h in search.search_files("relatorio", self.root)]
        self.assertNotIn("relatorio-cache", names)
        self.assertEqual(search.search_files("r", self.root), [])

    def test_limit(self):
        self.assertEqual(len(search.search_files("relatorio", self.root, 1)), 1)


if __name__ == "__main__":
    unittest.main()
