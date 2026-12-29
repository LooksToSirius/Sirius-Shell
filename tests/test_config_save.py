"""Testes da gravacao/recuperacao da config (scripts/config-save.py).

Rodar: python3 -m unittest discover -s tests
O caso central e o da revisao de 2026-12-29: settings corrompido
na inicializacao tem que restaurar do .bak bom, nao recomecar do
zero e sobrescrever o backup.
"""
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


class ConfigSave(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        os.makedirs(self.dir + "/scripts")
        os.makedirs(self.dir + "/config")
        shutil.copy(ROOT / "scripts/config-save.py",
                    self.dir + "/scripts/config-save.py")
        self.cfg = self.dir + "/config/settings.json"

    def save(self, payload):
        r = subprocess.run(
            [sys.executable, self.dir + "/scripts/config-save.py"],
            input=json.dumps(payload), capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def read(self, path):
        with open(path) as fh:
            return json.load(fh)

    def test_corrompido_restaura_do_bak(self):
        pathlib.Path(self.cfg).write_text("{corrompido!!!")
        json.dump({"language": "pt-BR", "analyzerFps": 60},
                  open(self.cfg + ".bak", "w"))
        out = self.save({"dnd": True})
        self.assertIn("recovered", out)
        self.assertEqual(self.read(self.cfg),
                         {"language": "pt-BR", "analyzerFps": 60,
                          "dnd": True})
        # backup bom nao foi sobrescrito pela recuperacao
        self.assertEqual(self.read(self.cfg + ".bak"),
                         {"language": "pt-BR", "analyzerFps": 60})
        self.assertTrue(any(
            f.startswith("settings.json.corrupt-")
            for f in os.listdir(self.dir + "/config")))

    def test_gravacao_normal_atualiza_bak(self):
        self.save({"a": 1})
        self.save({"a": 2})
        self.assertEqual(self.read(self.cfg), {"a": 2})
        self.assertEqual(self.read(self.cfg + ".bak"), {"a": 1})

    def test_primeira_execucao_sem_arquivo(self):
        out = self.save({"language": "en"})
        self.assertTrue(out["ok"])
        self.assertEqual(self.read(self.cfg), {"language": "en"})


if __name__ == "__main__":
    unittest.main()
