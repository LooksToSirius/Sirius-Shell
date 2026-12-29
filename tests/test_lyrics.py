"""Letras (lrclib): parse LRC e cache honesto.

Regressoes P1 2026-12-29: falha de rede virava cache negativo de
7 dias indistinguivel de "sem letra", cache corrompido dava
traceback e nunca retentava, LRC com duas marcas/[offset:]/fora
de ordem/instrumental quebrava -- e este arquivo era estilo
pytest, entao o unittest discover do check rodava 0 testes dele.
"""
import importlib.util
import io
import json
import os
import tempfile
import time
import unittest
import urllib.error
from unittest import mock

spec = importlib.util.spec_from_file_location(
    "lyrics", os.path.join(os.path.dirname(__file__), "..", "scripts", "lyrics.py"))
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


class ParseLrcTest(unittest.TestCase):
    def test_parse_basico(self):
        out = m.parse_lrc("[00:12.50]linha um\n[01:03.00]linha dois\nlixo")
        self.assertEqual(out, [{"t": 12.5, "text": "linha um"},
                               {"t": 63.0, "text": "linha dois"}])

    def test_duas_marcas_mesma_linha(self):
        out = m.parse_lrc("[00:10.00][00:20.00]refrao")
        self.assertEqual(out, [{"t": 10.0, "text": "refrao"},
                               {"t": 20.0, "text": "refrao"}])

    def test_offset_antecipa_e_atrasa(self):
        self.assertEqual(m.parse_lrc("[offset:+500]\n[00:10.00]a"),
                         [{"t": 9.5, "text": "a"}])
        self.assertEqual(m.parse_lrc("[offset:-250]\n[00:10.00]a"),
                         [{"t": 10.25, "text": "a"}])

    def test_fora_de_ordem_ordena_e_metadado_ignora(self):
        out = m.parse_lrc("[ti:Titulo]\n[ar:Artista]\n[00:30.00]depois\n"
                          "[00:05.00]antes")
        self.assertEqual([x["text"] for x in out], ["antes", "depois"])

    def test_instrumental_no_meio_mantem_pontas_corta(self):
        out = m.parse_lrc("[00:01.00]\n[00:05.00]canta\n[00:09.00]\n"
                          "[00:15.00]volta\n[00:20.00]")
        self.assertEqual(out, [{"t": 5.0, "text": "canta"},
                               {"t": 9.0, "text": ""},
                               {"t": 15.0, "text": "volta"}])

    def test_marca_inline_e_fracao_curta(self):
        out = m.parse_lrc("[00:12.5]<00:12.50>palavra <00:13.00>outra")
        self.assertEqual(out, [{"t": 12.5, "text": "palavra outra"}])


class CacheFreshTest(unittest.TestCase):
    def test_ttls(self):
        now = time.time()
        self.assertTrue(m.cache_fresh("x", {"found": True}, now))
        self.assertTrue(m.cache_fresh(
            "x", {"found": False, "v": m.CACHE_VERSION,
                  "fetched_at": now - 3600}, now))
        self.assertFalse(m.cache_fresh(
            "x", {"found": False, "v": m.CACHE_VERSION,
                  "fetched_at": now - m.NEGATIVE_TTL - 1}, now))

    def test_legado_sem_versao_confia_so_1h(self):
        now = time.time()
        self.assertTrue(m.cache_fresh(
            "x", {"found": False, "fetched_at": now - 60}, now))
        self.assertFalse(m.cache_fresh(
            "x", {"found": False, "fetched_at": now - 7200}, now))

    def test_erro_e_corrompido_nunca_frescos(self):
        now = time.time()
        self.assertFalse(m.cache_fresh(
            "x", {"found": False, "error": "network",
                  "fetched_at": now}, now))
        self.assertFalse(m.cache_fresh("x", "lixo", now))
        self.assertFalse(m.cache_fresh("x", None, now))


class FetchTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        patcher = mock.patch.object(m, "CACHE", self.tmp.name)
        patcher.start()
        self.addCleanup(patcher.stop)

    def _ok(self, payload):
        return mock.patch.object(
            m.urllib.request, "urlopen",
            return_value=io.BytesIO(json.dumps(payload).encode()))

    def _http_error(self, code):
        err = urllib.error.HTTPError("url", code, "x", None, None)
        return mock.patch.object(
            m.urllib.request, "urlopen", side_effect=err)

    def test_encontra_e_cacheia(self):
        with self._ok({"syncedLyrics": "[00:01.00]oi",
                       "plainLyrics": "oi"}) as up:
            r = m.fetch("a", "t")
            self.assertTrue(r["found"])
            self.assertEqual(r["synced"], [{"t": 1.0, "text": "oi"}])
            r2 = m.fetch("a", "t")  # cache: sem segunda chamada
            self.assertTrue(r2["found"])
            self.assertEqual(up.call_count, 1)

    def test_404_negativo_cacheavel(self):
        with self._http_error(404) as up:
            r = m.fetch("a", "t")
            self.assertFalse(r["found"])
            self.assertNotIn("error", r)
            m.fetch("a", "t")
            self.assertEqual(up.call_count, 1)

    def test_500_transitorio_nao_cacheia(self):
        with self._http_error(500) as up:
            r = m.fetch("a", "t")
            self.assertFalse(r["found"])
            self.assertEqual(r["error"], "http-500")
            m.fetch("a", "t")  # tenta de novo, nao serve o erro
            self.assertEqual(up.call_count, 2)
        self.assertEqual(os.listdir(self.tmp.name), [])

    def test_rede_transitorio_nao_cacheia(self):
        with mock.patch.object(m.urllib.request, "urlopen",
                               side_effect=OSError("sem rede")):
            r = m.fetch("a", "t")
            self.assertEqual(r["error"], "network")
        self.assertEqual(os.listdir(self.tmp.name), [])

    def test_cache_corrompido_busca_de_novo(self):
        path = m._cache_path("a", "t", "", 0)
        with open(path, "w") as f:
            f.write("{quebrado")
        with self._ok({"plainLyrics": "letra"}):
            r = m.fetch("a", "t")
        self.assertTrue(r["found"])
        self.assertEqual(r["plain"], "letra")

    def test_duracao_separa_versoes(self):
        self.assertNotEqual(m._cache_path("a", "t", "alb", 200),
                            m._cache_path("a", "t", "alb", 320))


if __name__ == "__main__":
    unittest.main()
