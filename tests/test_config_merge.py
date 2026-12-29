"""Regressao do item 5 da auditoria de acabamento (2026-12-29):
edicao externa do settings.json divergia da UI em silencio ao voltar
a um valor antigo, porque o merge comparava com lastSaved (ultima
gravacao nossa) em vez do ultimo conteudo visto no disco.

O merge vive no onLoaded do FileView em config/Config.qml; aqui
travamos os invariantes no fonte e executamos as funcoes reais de
eco (extraidas do QML) em node, quando disponivel.
"""
import pathlib
import re
import shutil
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
CONFIG = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")


class ConfigMergeInvariants(unittest.TestCase):
    def test_base_do_merge_e_o_disco_nao_a_ultima_gravacao(self):
        self.assertIn("const base = root.lastFileData || {}", CONFIG)
        self.assertNotIn("const base = root.lastSaved", CONFIG)

    def test_edicao_externa_nao_e_barrada_por_pendente(self):
        # O gate antigo era `if (external && !pending)`; conflito agora
        # aplica o disco e avisa, nunca ignora em silencio.
        self.assertNotIn("external && !pending", CONFIG)
        self.assertIn("conflicts.push(k)", CONFIG)
        self.assertIn("mudou por fora e venceu", CONFIG)

    def test_propria_gravacao_e_registrada_para_reconhecer_eco(self):
        self.assertIn("root.ownWrites = root.ownWrites.concat([payload])",
                      CONFIG)
        self.assertIn("root.ownEchoIndex(c) >= 0", CONFIG)

    def test_primeira_carga_guarda_base_do_disco(self):
        self.assertIn("root.lastFileData = root.cloneValue(c)", CONFIG)


@unittest.skipUnless(shutil.which("node"), "node indisponivel")
class OwnEchoFunctions(unittest.TestCase):
    def _extract(self, name):
        m = re.search(r"(    function %s\(.*?\n    \}\n)" % name,
                      CONFIG, re.S)
        self.assertIsNotNone(m, name)
        return m.group(1)

    def test_eco_da_propria_gravacao(self):
        js = """
const root = { ownWrites: [
  JSON.stringify({language: "pt-BR", mode: "dark"}),
  JSON.stringify({language: "pt-BR", mode: "dark", panelOpacity: 0.5})
]};
root.sameValue = function(a, b) {
    return JSON.stringify(a) === JSON.stringify(b) };
%s
%s
const assert = require("assert");
// Eco exato da primeira gravacao, com chave desconhecida a mais
// (config-save.py mescla o payload no arquivo).
assert.strictEqual(root.ownEchoIndex(
  {language: "pt-BR", mode: "dark", desconhecida: 1}), 0);
// Edicao externa de verdade nao e eco de nenhuma gravacao.
assert.strictEqual(root.ownEchoIndex(
  {language: "en", mode: "light"}), -1);
// Voltar ao valor antigo DEPOIS do eco consumido nao e eco:
// e edicao externa e tem que aplicar (o bug do item 5).
root.ownWrites = [];
assert.strictEqual(root.ownEchoIndex(
  {language: "pt-BR", mode: "dark"}), -1);
// Valor de gravacao nossa ainda sem eco e reconhecido por chave.
root.ownWrites = [JSON.stringify({panelOpacity: 0.5})];
assert.strictEqual(root.isOwnValue("panelOpacity", 0.5), true);
assert.strictEqual(root.isOwnValue("panelOpacity", 0.7), false);
console.log("ok");
""" % (self._extract("ownEchoIndex").replace(
            "function ownEchoIndex", "root.ownEchoIndex = function"),
       self._extract("isOwnValue").replace(
            "function isOwnValue", "root.isOwnValue = function"))
        r = subprocess.run(["node", "-e", js], capture_output=True,
                           text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("ok", r.stdout)


if __name__ == "__main__":
    unittest.main()
