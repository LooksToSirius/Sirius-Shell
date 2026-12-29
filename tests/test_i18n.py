"""i18n: os 7 dicionarios com exatamente o mesmo conjunto de chaves.

String nova entra nos 8 idiomas (pt-BR e a fonte no codigo); este
teste transforma a contagem manual da auditoria em rede automatica.
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LANGS = ("en", "es", "fr", "de", "it", "ja", "zh")


def load_dicts():
    text = (ROOT / "config" / "I18n.qml").read_text(encoding="utf-8")
    decoder = json.JSONDecoder()
    dicts = {}
    for lang in LANGS:
        marker = f'"{lang}": {{'
        i = text.index(marker) + len(marker) - 1
        obj, _ = decoder.raw_decode(text[i:])
        dicts[lang] = obj
    return dicts


class I18nKeys(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dicts = load_dicts()

    def test_all_dictionaries_present_and_nonempty(self):
        for lang in LANGS:
            self.assertGreater(len(self.dicts[lang]), 100, lang)

    def test_same_key_set_everywhere(self):
        base = set(self.dicts["en"])
        for lang in LANGS:
            self.assertEqual(set(self.dicts[lang]), base,
                             f"{lang} diverge do en")

    def test_no_empty_translation(self):
        for lang in LANGS:
            empty = [k for k, v in self.dicts[lang].items() if not str(v).strip()]
            self.assertEqual(empty, [], f"{lang} com traducao vazia")


if __name__ == "__main__":
    unittest.main()
