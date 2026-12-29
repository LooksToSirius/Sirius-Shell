"""Backend OpenCode da Moon (scripts/moon.py), sem rede.

urlopen e mockado: nada sai da maquina e nenhum limite e gasto.
A ponte (Moon/Muse de verdade) tem que continuar intacta.
"""
import contextlib
import importlib.util
import io
import json
import os
import stat
import tempfile
import unittest
import urllib.error
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "moon", ROOT / "scripts" / "moon.py")
moon = importlib.util.module_from_spec(spec)
spec.loader.exec_module(moon)


class FakeResponse:
    def __init__(self, payload):
        self.body = json.dumps(payload).encode()

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False

    def read(self):
        return self.body


def http_error(code, body=b""):
    return urllib.error.HTTPError(
        moon.OPENCODE_CHAT_URL, code, "erro", {}, io.BytesIO(body))


class MoonOpencode(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        base = Path(self.tmp.name)
        self.state = base / "state"
        self.state.mkdir()
        self.settings = base / "settings.json"
        self.opencode_key_file = base / "opencode.key"
        self.api_key_file = base / "moon.key"
        saved = {name: getattr(moon, name) for name in
                 ("STATE_DIR", "HISTORY", "INBOX", "PRESENCE", "SETTINGS",
                  "OPENCODE_KEY_FILE")}
        self.addCleanup(lambda: [setattr(moon, k, v)
                                 for k, v in saved.items()])
        moon.STATE_DIR = str(self.state)
        moon.HISTORY = str(self.state / "history.jsonl")
        moon.INBOX = str(self.state / "inbox.jsonl")
        moon.PRESENCE = str(self.state / "presence.json")
        moon.SETTINGS = str(self.settings)
        moon.OPENCODE_KEY_FILE = str(self.opencode_key_file)
        env = mock.patch.dict(os.environ)
        env.start()
        self.addCleanup(env.stop)
        for var in ("OPENCODE_API_KEY", "MOON_API_KEY", "OPENAI_API_KEY"):
            os.environ.pop(var, None)
        self.write_settings({"moonBackend": "opencode",
                             "moonApiKeyFile": str(self.api_key_file)})

    def write_settings(self, data):
        self.settings.write_text(json.dumps(data), encoding="utf-8")

    def capture(self, fn, *args, **kwargs):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            fn(*args, **kwargs)
        return json.loads(out.getvalue())

    # -- backend / missing / status -------------------------------------
    def test_default_model_is_deepseek_and_key_missing(self):
        cfg = moon.load_settings()
        self.assertEqual(moon.backend_of(cfg), "opencode")
        self.assertEqual(moon.opencode_model(cfg),
                         "deepseek-v4.1-flash-free")
        self.assertEqual(moon.missing_for(cfg, "opencode"), ["key"])
        status = moon.status_data(cfg)
        self.assertEqual(status["backend"], "opencode")
        self.assertFalse(status["ready"])
        self.assertFalse(status["answersNow"])
        self.assertFalse(status["isClaude"])
        self.assertEqual(status["missing"], ["key"])
        self.assertEqual(status["opencodeModel"],
                         "deepseek-v4.1-flash-free")
        self.assertFalse(status["opencodeKeyPresent"])
        self.assertEqual(status["opencode"]["model"],
                         "deepseek-v4.1-flash-free")
        self.assertFalse(status["opencode"]["keyPresent"])

    def test_empty_model_is_missing_too(self):
        cfg = dict(moon.DEFAULTS, moonBackend="opencode",
                   moonOpencodeModel="  ")
        self.assertEqual(moon.missing_for(cfg, "opencode"),
                         ["model", "key"])

    def test_key_from_env_makes_it_ready(self):
        os.environ["OPENCODE_API_KEY"] = " chave-env "
        cfg = moon.load_settings()
        self.assertEqual(moon.opencode_key(), "chave-env")
        self.assertEqual(moon.missing_for(cfg, "opencode"), [])
        status = moon.status_data(cfg)
        self.assertTrue(status["ready"])
        self.assertTrue(status["answersNow"])
        self.assertTrue(status["opencodeKeyPresent"])
        self.assertTrue(status["opencodeConfigured"])

    def test_key_from_file_and_env_wins(self):
        self.opencode_key_file.write_text("chave-arquivo\n")
        self.assertEqual(moon.opencode_key(), "chave-arquivo")
        os.environ["OPENCODE_API_KEY"] = "chave-env"
        self.assertEqual(moon.opencode_key(), "chave-env")

    # -- chamada ---------------------------------------------------------
    def test_call_builds_endpoint_model_persona_and_auth(self):
        os.environ["OPENCODE_API_KEY"] = "segredo"
        cfg = dict(moon.DEFAULTS, moonBackend="opencode",
                   moonOpencodeModel="big-pickle", moonSystemPrompt="")
        history = [{"role": "user", "text": "oi"}]
        seen = {}

        def fake_urlopen(req, timeout=None):
            seen["url"] = req.full_url
            seen["method"] = req.get_method()
            seen["auth"] = req.get_header("Authorization")
            seen["body"] = json.loads(req.data.decode())
            return FakeResponse({"choices": [
                {"message": {"content": " resposta "}}]})

        with mock.patch.object(moon.urllib.request, "urlopen",
                               fake_urlopen):
            reply = moon.call_opencode(cfg, history)
        self.assertEqual(reply, "resposta")
        self.assertEqual(
            seen["url"],
            "https://opencode.ai/inference/openai/v1/chat/completions")
        self.assertEqual(seen["method"], "POST")
        self.assertEqual(seen["auth"], "Bearer segredo")
        self.assertEqual(seen["body"]["model"], "big-pickle")
        self.assertEqual(seen["body"]["messages"][0],
                         {"role": "system",
                          "content": moon.DEFAULT_SYSTEM})
        self.assertEqual(seen["body"]["messages"][1],
                         {"role": "user", "content": "oi"})

    def test_custom_system_prompt_wins_over_persona(self):
        cfg = dict(moon.DEFAULTS, moonSystemPrompt="persona custom")
        msgs = moon.chat_messages(cfg, [])
        self.assertEqual(msgs[0]["content"], "persona custom")

    # -- erros honestos --------------------------------------------------
    def test_error_codes(self):
        cases = [
            (http_error(429, b'{"error":"FreeUsageLimitError"}'),
             "opencode-limit"),
            (http_error(400, b"FreeUsageLimitError"),
             "opencode-limit"),
            (http_error(401), "opencode-auth"),
            (http_error(403), "opencode-refused"),
            (http_error(400, b"Free-tier chat models require OpenCode"),
             "opencode-refused"),
            (urllib.error.URLError("sem rede"), "opencode-network"),
            (TimeoutError(), "opencode-network"),
        ]
        for exc, code in cases:
            self.assertEqual(moon.error_code(exc, "opencode"), code, code)
            self.assertIn(code, moon.OPENCODE_ERRORS)

    def test_send_429_reports_daily_limit(self):
        os.environ["OPENCODE_API_KEY"] = "segredo"

        def fake_urlopen(req, timeout=None):
            raise http_error(429, b'{"error":"FreeUsageLimitError"}')

        with mock.patch.object(moon.urllib.request, "urlopen",
                               fake_urlopen):
            result = self.capture(moon.cmd_send, "oi")
        self.assertFalse(result["ok"])
        self.assertEqual(result["backend"], "opencode")
        self.assertEqual(result["code"], "opencode-limit")
        self.assertIn("Limite diário", result["error"])

    def test_send_403_reports_refusal(self):
        os.environ["OPENCODE_API_KEY"] = "segredo"

        def fake_urlopen(req, timeout=None):
            raise http_error(403, b"forbidden")

        with mock.patch.object(moon.urllib.request, "urlopen",
                               fake_urlopen):
            result = self.capture(moon.cmd_send, "oi")
        self.assertFalse(result["ok"])
        self.assertEqual(result["code"], "opencode-refused")
        self.assertIn("recusou o modelo gratuito", result["error"])

    def test_send_without_key_is_incomplete_and_offline(self):
        with mock.patch.object(moon.urllib.request, "urlopen") as urlopen:
            result = self.capture(moon.cmd_send, "oi")
        urlopen.assert_not_called()
        self.assertFalse(result["ok"])
        self.assertEqual(result["code"], "incomplete")
        self.assertEqual(result["missing"], ["key"])

    # -- doctor (GET models, sem gastar limite) --------------------------
    def test_doctor_checks_key_and_model_list_only(self):
        os.environ["OPENCODE_API_KEY"] = "segredo"
        seen = {}

        def fake_urlopen(req, timeout=None):
            seen["url"] = req.full_url
            seen["method"] = req.get_method()
            seen["auth"] = req.get_header("Authorization")
            return FakeResponse({"data": [
                {"id": "deepseek-v4.1-flash-free"}, {"id": "big-pickle"}]})

        with mock.patch.object(moon.urllib.request, "urlopen",
                               fake_urlopen):
            result = self.capture(moon.cmd_doctor)
        self.assertTrue(result["ok"])
        self.assertEqual(seen["url"],
                         "https://opencode.ai/inference/v1/models")
        self.assertEqual(seen["method"], "GET")
        self.assertEqual(seen["auth"], "Bearer segredo")
        checks = {c["id"]: c["ok"] for c in result["checks"]}
        self.assertTrue(checks["model"])
        self.assertTrue(checks["key"])
        self.assertTrue(checks["opencode"])
        self.assertTrue(checks["model-available"])

    def test_doctor_model_not_in_list(self):
        os.environ["OPENCODE_API_KEY"] = "segredo"
        self.write_settings({"moonBackend": "opencode",
                             "moonOpencodeModel": "modelo-que-saiu",
                             "moonApiKeyFile": str(self.api_key_file)})

        def fake_urlopen(req, timeout=None):
            return FakeResponse({"data": [{"id": "big-pickle"}]})

        with mock.patch.object(moon.urllib.request, "urlopen",
                               fake_urlopen):
            result = self.capture(moon.cmd_doctor)
        self.assertFalse(result["ok"])
        self.assertEqual(result["code"], "opencode-model-not-found")

    # -- set-key / clear-key ---------------------------------------------
    def test_set_and_clear_opencode_key_via_cli(self):
        with mock.patch.object(moon.sys, "stdin",
                               io.StringIO("minha-chave\n")):
            result = self.capture(
                moon.main, ["moon.py", "set-key", "--opencode"])
        self.assertTrue(result["ok"])
        self.assertTrue(result["opencodeKeyPresent"])
        self.assertEqual(
            self.opencode_key_file.read_text().strip(), "minha-chave")
        mode = stat.S_IMODE(os.stat(self.opencode_key_file).st_mode)
        self.assertEqual(mode, 0o600)
        # A chave da API continua intocada/ausente.
        self.assertFalse(self.api_key_file.exists())

        result = self.capture(
            moon.main, ["moon.py", "clear-key", "--opencode"])
        self.assertTrue(result["ok"])
        self.assertFalse(result["opencodeKeyPresent"])
        self.assertFalse(self.opencode_key_file.exists())

    def test_plain_set_key_still_writes_api_key(self):
        with mock.patch.object(moon.sys, "stdin",
                               io.StringIO("chave-api\n")):
            result = self.capture(moon.main, ["moon.py", "set-key"])
        self.assertTrue(result["ok"])
        self.assertEqual(self.api_key_file.read_text().strip(), "chave-api")
        self.assertFalse(self.opencode_key_file.exists())
        result = self.capture(moon.main, ["moon.py", "clear-key"])
        self.assertTrue(result["ok"])
        self.assertFalse(self.api_key_file.exists())

    # -- ponte e demais backends sem regressao ---------------------------
    def test_bridge_queues_without_network(self):
        self.write_settings({"moonBackend": "bridge",
                             "moonApiKeyFile": str(self.api_key_file)})
        with mock.patch.object(moon.urllib.request, "urlopen") as urlopen:
            result = self.capture(moon.cmd_send, "oi, Moon")
        urlopen.assert_not_called()
        self.assertTrue(result["ok"])
        self.assertEqual(result["status"], "queued")
        self.assertEqual(result["backend"], "bridge")
        inbox = moon.read_jsonl(moon.INBOX)
        self.assertEqual([m["text"] for m in inbox], ["oi, Moon"])
        status = moon.status_data()
        self.assertTrue(status["isClaude"])
        self.assertFalse(status["answersNow"])
        self.assertEqual(status["pending"], 1)

    def test_auto_never_picks_opencode(self):
        os.environ["OPENCODE_API_KEY"] = "segredo"
        cfg = dict(moon.DEFAULTS, moonBackend="auto",
                   moonApiKeyFile=str(self.api_key_file))
        self.assertEqual(moon.backend_of(cfg), "bridge")

    def test_api_backend_unchanged(self):
        cfg = dict(moon.DEFAULTS, moonBackend="api",
                   moonApiKeyFile=str(self.api_key_file))
        self.assertEqual(moon.backend_of(cfg), "api")
        self.assertEqual(moon.missing_for(cfg, "api"), ["model", "key"])
        self.assertEqual(moon.error_code(http_error(401)), "api-auth")
        self.assertEqual(moon.error_code(http_error(429)),
                         "api-rate-limit")


if __name__ == "__main__":
    unittest.main()
