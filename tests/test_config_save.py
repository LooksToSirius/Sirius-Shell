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

    def test_corrompido_sem_bak_avisa_sem_backup(self):
        pathlib.Path(self.cfg).write_text("{corrompido!!!")
        out = self.save({"dnd": True})
        # aviso nao pode dizer que restaurou backup inexistente
        self.assertEqual(out.get("recoveredKind"), "corrupt-no-backup")
        self.assertEqual(self.read(self.cfg), {"dnd": True})

    def test_settings_sumiu_restaura_bak(self):
        json.dump({"language": "pt-BR"}, open(self.cfg + ".bak", "w"))
        out = self.save({"dnd": True})
        self.assertEqual(out.get("recoveredKind"), "missing-backup")
        self.assertEqual(self.read(self.cfg),
                         {"language": "pt-BR", "dnd": True})

    def test_reset_apaga_settings_e_bak(self):
        self.save({"language": "pt-BR"})
        self.save({"language": "en"})
        self.assertTrue(os.path.exists(self.cfg + ".bak"))
        r = subprocess.run(
            [sys.executable, self.dir + "/scripts/config-save.py",
             "--reset"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(json.loads(r.stdout)["reset"])
        self.assertFalse(os.path.exists(self.cfg))
        self.assertFalse(os.path.exists(self.cfg + ".bak"))
        # gravacao seguinte nao ressuscita preferencia antiga
        self.save({"dnd": True})
        self.assertEqual(self.read(self.cfg), {"dnd": True})

    def test_primeira_execucao_sem_arquivo(self):
        out = self.save({"language": "en"})
        self.assertTrue(out["ok"])
        self.assertEqual(self.read(self.cfg), {"language": "en"})


if __name__ == "__main__":
    unittest.main()
