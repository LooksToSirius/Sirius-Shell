"""Clipboard: segredo fora do historico, limites e permissoes."""
import importlib.util
import json
import os
import stat
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "clipboard", os.path.join(ROOT, "scripts", "clipboard.py"))
clip = importlib.util.module_from_spec(spec)
spec.loader.exec_module(clip)


class Sensitive(unittest.TestCase):
    def test_secrets_are_sensitive(self):
        for text in [
            "-----BEGIN OPENSSH PRIVATE KEY-----\nabc",
            "AKIAIOSFODNN7EXAMPLE",
            "ghp_1234567890abcdefghijklmnopqrstuv",
            "sk-proj1234567890abcdefghijklmnopqrst",
            "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abc123",
            "password=hunter2segredo",
            "senha: minha-senha-real",
            "Authorization: Bearer abcdef0123456789abcdef",
            "4111 1111 1111 1111",          # cartao de teste, Luhn ok
            "123.456.789-09",               # CPF formatado
            "Xk9#mQ2$vL8pZw",               # senha gerada, classes misturadas
        ]:
            self.assertTrue(clip.looks_sensitive(text), text)

    def test_normal_text_is_not_sensitive(self):
        for text in [
            "reuniao amanha as 10h com o pessoal",
            "https://example.com/pagina?x=1",
            "/home/rafael/projetos/sirius-shell",
            "rafael@example.com",
            "git commit -m 'corrige o painel'",
            "123456",                        # numero curto comum
            "Supercalifragilistico",         # palavra longa, uma classe
        ]:
            self.assertFalse(clip.looks_sensitive(text), text)


class Store(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        os.environ["SIRIUS_STATE_DIR"] = self.tmp.name

    def tearDown(self):
        os.environ.pop("SIRIUS_STATE_DIR", None)
        self.tmp.cleanup()

    def test_secret_never_stored(self):
        data = {"items": [], "pins_imported": True}
        status, item = clip.add_text(data, "Xk9#mQ2$vL8pZw")
        self.assertEqual(status, "sensitive")
        self.assertEqual(data["items"], [])

    def test_limits_and_dedupe(self):
        data = {"items": [], "pins_imported": True}
        for i in range(clip.MAX_ITEMS + 10):
            clip.add_text(data, f"texto numero {i} da copia")
        unpinned = [i for i in data["items"] if not i["pinned"]]
        self.assertEqual(len(unpinned), clip.MAX_ITEMS)
        status, _ = clip.add_text(data, "texto numero 59 da copia")
        self.assertEqual(status, "duplicate")
        self.assertEqual(data["items"][0]["text"],
                         "texto numero 59 da copia")

    def test_too_big_refused_not_truncated(self):
        data = {"items": [], "pins_imported": True}
        status, _ = clip.add_text(data, "a" * (clip.MAX_ITEM_BYTES + 1))
        self.assertEqual(status, "too-big")
        self.assertEqual(data["items"], [])

    def test_state_file_is_0600(self):
        data = {"items": [], "pins_imported": True}
        clip.add_text(data, "copia comum de teste")
        clip.save(data)
        mode = stat.S_IMODE(os.stat(clip.store_path()).st_mode)
        self.assertEqual(mode, 0o600)

    def test_legacy_sensitive_pin_imported_masked(self):
        with open(os.path.join(self.tmp.name, "clipboard-pins.json"),
                  "w", encoding="utf-8") as f:
            json.dump(["Xk9#mQ2$vL8pZw", "endereco da loja"], f)
        data = clip.import_legacy_pins({"items": []})
        by_text = {i["text"]: i for i in data["items"]}
        self.assertTrue(by_text["Xk9#mQ2$vL8pZw"]["masked"])
        self.assertFalse(by_text["endereco da loja"]["masked"])
        pub = clip.public_item(by_text["Xk9#mQ2$vL8pZw"])
        self.assertNotIn("Xk9", pub["preview"])

    def test_clear_keeps_pins(self):
        data = {"items": [], "pins_imported": True}
        clip.add_text(data, "fica fixado aqui", pinned=True)
        clip.add_text(data, "some no limpar tudo")
        clip.save(data)
        clip.cmd_clear()
        left = clip.load()["items"]
        self.assertEqual([i["text"] for i in left], ["fica fixado aqui"])


if __name__ == "__main__":
    unittest.main()


class ImageHistory(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        os.environ["SIRIUS_STATE_DIR"] = self.tmp.name

    def tearDown(self):
        os.environ.pop("SIRIUS_STATE_DIR", None)
        self.tmp.cleanup()

    def test_png_stored_0600_and_public_thumb(self):
        data = {"items": [], "pins_imported": True}
        raw = clip.PNG_MAGIC + b"fake-png-body"
        status, item = clip.add_image(data, raw)
        self.assertEqual(status, "stored")
        path = os.path.join(clip.image_dir(), item["file"])
        self.assertEqual(stat.S_IMODE(os.stat(path).st_mode), 0o600)
        pub = clip.public_item(item)
        self.assertEqual(pub["kind"], "image")
        self.assertTrue(pub["thumb"].endswith(".png"))

    def test_non_png_and_too_big_refused(self):
        data = {"items": [], "pins_imported": True}
        self.assertEqual(clip.add_image(data, b"not png")[0], "not-png")
        big = clip.PNG_MAGIC + b"x" * clip.MAX_IMAGE_BYTES
        self.assertEqual(clip.add_image(data, big)[0], "too-big")

    def test_delete_and_clear_remove_files(self):
        data = {"items": [], "pins_imported": True}
        _, item = clip.add_image(data, clip.PNG_MAGIC + b"body")
        clip.save(data)
        clip.cmd_delete(item["id"])
        self.assertFalse(os.path.exists(
            os.path.join(clip.image_dir(), item["file"])))
