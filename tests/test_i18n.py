"""i18n: os 7 dicionarios com exatamente o mesmo conjunto de chaves.

String nova entra nos 8 idiomas (pt-BR e a fonte no codigo); este
teste transforma a contagem manual da auditoria em rede automatica.
"""
import json
import re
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

    def test_every_tr_literal_has_dictionary_entry(self):
        # O bug do clipboard (2027-01-01): string com I18n.tr mas sem
        # chave em dicionario nenhum cai no fallback pt-BR em todo
        # idioma. Literal no codigo exige entrada nos 7.
        literals = set()
        for path in ROOT.rglob("*"):
            if path.suffix not in (".qml", ".js"):
                continue
            if "tests" in path.parts:
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            for m in re.finditer(r'I18n\.tr\("((?:[^"\\]|\\.)*)"\)', text):
                try:
                    literals.add(json.loads('"' + m.group(1) + '"'))
                except Exception:
                    pass
            for m in re.finditer(r"I18n\.tr\('((?:[^'\\]|\\.)*)'\)", text):
                literals.add(m.group(1))
        self.assertGreater(len(literals), 100)
        for lang in LANGS:
            missing = sorted(l for l in literals
                             if l not in self.dicts[lang])
            self.assertEqual(missing, [],
                             f"{lang} sem entrada pra literal tr")

    def test_no_empty_translation(self):
        for lang in LANGS:
            empty = [k for k, v in self.dicts[lang].items() if not str(v).strip()]
            self.assertEqual(empty, [], f"{lang} com traducao vazia")


if __name__ == "__main__":
    unittest.main()
