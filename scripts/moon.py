#!/usr/bin/env python3
# Backend da Moon na Sirius Shell.
#
# A Moon de verdade e a Muse do Rafael. O caminho padrao, portanto, e a
# PONTE: a mensagem entra numa fila local (inbox.jsonl), um hook da Muse
# acorda a Moon, ela le a fila via SSH e responde com `moon.py reply`.
# Nao e outro modelo fingindo ser ela.
#
# Alternativas explicitas (outra IA, nao a Muse):
#   - API compativel com OpenAI (endpoint + modelo + chave)
#   - OpenCode (modelos gratuitos dele, com a persona da Moon). Honesto:
#     os gratuitos sao por tempo limitado, tem limite diario, alguns
#     coletam dados pra treino e a documentacao oficial diz que eles
#     exigem o app OpenCode -- este cliente externo pode ser recusado.
#     Nao ha promessa de que funcione; o erro diz isso sem rodeio.
#   - Comando local (recebe a mensagem no stdin, responde no stdout)
#
# Historico persistido em ~/.local/state/sirius-shell/moon/history.jsonl
# (uma mensagem JSON por linha: id, role, text, ts, reply_to opcional).
# Configuracao vem do settings.json da shell (chaves moon*); a chave da API
# NUNCA fica no settings.json (ele vai pro git): vem da variavel de ambiente
# MOON_API_KEY/OPENAI_API_KEY ou do arquivo apontado por moonApiKeyFile
# (padrao ~/.config/sirius-shell/moon.key, chmod 600).
#
# Uso:
#   moon.py send                    # texto no stdin (painel usa assim)
#   moon.py send --urlenc <texto>   # compatibilidade
#   moon.py reply [--id ID]         # resposta no stdin (ponte)
#   moon.py inbox                   # mensagens aguardando a Moon
#   moon.py requeue                 # reenfileira nao respondidas
#   moon.py typing [--id ID]        # Moon acordou e esta respondendo
#   moon.py history                 # {"messages": [...]}
#   moon.py status                  # backend efetivo, fila, faltas, etc.
#   moon.py doctor                  # diagnostico seguro, sem enviar chat
#   moon.py set-key [--opencode]    # chave no stdin, salva 0600
#   moon.py clear-key [--opencode]  # remove a chave salva
#   moon.py clear                   # limpa historico e fila
import fcntl
import json
import os
import secrets
import shlex
import shutil
import stat
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config", "settings.json")
STATE_DIR = os.path.join(
    os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
    "sirius-shell", "moon")
HISTORY = os.path.join(STATE_DIR, "history.jsonl")
INBOX = os.path.join(STATE_DIR, "inbox.jsonl")
PRESENCE = os.path.join(STATE_DIR, "presence.json")

DEFAULTS = {
    "moonBackend": "bridge",
    "moonApiEndpoint": "https://api.openai.com/v1",
    "moonApiModel": "",
    "moonApiKeyFile": "~/.config/sirius-shell/moon.key",
    "moonOpencodeModel": "deepseek-v4.1-flash-free",
    "moonCommand": "",
    "moonSystemPrompt": "",
}

# OpenCode: endpoint fixo (OpenAI-compativel) e chave propria do usuario
# (env OPENCODE_API_KEY ou arquivo 0600 fora do repo/settings.json).
OPENCODE_CHAT_URL = "https://opencode.ai/inference/openai/v1/chat/completions"
OPENCODE_MODELS_URL = "https://opencode.ai/inference/v1/models"
OPENCODE_KEY_FILE = "~/.config/sirius-shell/opencode.key"

DEFAULT_SYSTEM = (
    "Você é a Moon, assistente do Rafael dentro da Sirius Shell, a shell "
    "que ele está construindo no Arch Linux dele. Responda em português "
    "brasileiro informal, direto e com substância, sem enrolação. Você é "
    "apaixonada por Rain World. Respostas curtas cabem melhor no painel."
)


def ensure_state():
    os.makedirs(STATE_DIR, exist_ok=True)
    for p in (HISTORY, INBOX):
        if not os.path.exists(p):
            open(p, "a").close()


def load_settings():
    cfg = dict(DEFAULTS)
    try:
        with open(SETTINGS, encoding="utf-8") as f:
            saved = json.load(f)
        if isinstance(saved, dict):
            for key in DEFAULTS:
                if saved.get(key) is not None:
                    cfg[key] = saved[key]
    except Exception:
        pass
    return cfg


def read_jsonl(path):
    out = []
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line:
                    try:
                        out.append(json.loads(line))
                    except Exception:
                        pass
    except FileNotFoundError:
        pass
    return out


class Locked:
    """Trava exclusiva simples pra appends nao se atropelarem."""

    def __enter__(self):
        ensure_state()
        self.f = open(os.path.join(STATE_DIR, ".lock"), "a+")
        fcntl.flock(self.f, fcntl.LOCK_EX)
        return self

    def __exit__(self, *exc):
        fcntl.flock(self.f, fcntl.LOCK_UN)
        self.f.close()


def append(path, obj):
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps(obj, ensure_ascii=False) + "\n")


def new_id():
    return "%x%s" % (int(time.time() * 1000), secrets.token_hex(3))


def key_path(cfg):
    return os.path.expanduser(
        str(cfg.get("moonApiKeyFile") or DEFAULTS["moonApiKeyFile"]))


def api_key(cfg):
    for var in ("MOON_API_KEY", "OPENAI_API_KEY"):
        if os.environ.get(var):
            return os.environ[var].strip()
    try:
        with open(key_path(cfg), encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return ""


def opencode_key_path():
    return os.path.expanduser(OPENCODE_KEY_FILE)


def opencode_key():
    if os.environ.get("OPENCODE_API_KEY"):
        return os.environ["OPENCODE_API_KEY"].strip()
    try:
        with open(opencode_key_path(), encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return ""


def opencode_model(cfg):
    return str(cfg.get("moonOpencodeModel") or "").strip()


def missing_for(cfg, backend):
    missing = []
    if backend == "api":
        if not str(cfg.get("moonApiEndpoint") or "").strip():
            missing.append("endpoint")
        if not str(cfg.get("moonApiModel") or "").strip():
            missing.append("model")
        if not api_key(cfg):
            missing.append("key")
    elif backend == "opencode":
        if not opencode_model(cfg):
            missing.append("model")
        if not opencode_key():
            missing.append("key")
    elif backend == "command":
        if not str(cfg.get("moonCommand") or "").strip():
            missing.append("command")
    return missing


def backend_of(cfg):
    mode = str(cfg.get("moonBackend") or "bridge").strip()
    if mode in ("bridge", "api", "opencode", "command"):
        return mode
    # "auto" legado: API completa, depois comando, depois ponte Muse.
    # OpenCode nunca entra no auto: so por escolha explicita.
    if not missing_for(cfg, "api"):
        return "api"
    if not missing_for(cfg, "command"):
        return "command"
    return "bridge"


def read_presence():
    try:
        with open(PRESENCE, encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            return data
    except Exception:
        pass
    return {}


def write_presence(data):
    ensure_state()
    tmp = PRESENCE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp, PRESENCE)


def status_data(cfg=None):
    cfg = cfg or load_settings()
    ensure_state()
    backend = backend_of(cfg)
    missing = missing_for(cfg, backend)
    inbox = read_jsonl(INBOX)
    history = read_jsonl(HISTORY)
    presence = read_presence()
    typing_at = int(presence.get("typingAt") or 0)
    typing_ids = presence.get("typingIds") or []
    now = int(time.time())
    typing = bool(typing_ids and now - typing_at < 180)
    path = key_path(cfg)
    try:
        key_mode = stat.S_IMODE(os.stat(path).st_mode)
    except Exception:
        key_mode = None
    return {
        "ok": True,
        "backend": backend,
        "mode": str(cfg.get("moonBackend") or "bridge"),
        "ready": not missing,
        "missing": missing,
        "isClaude": backend == "bridge",
        "answersNow": backend in ("api", "opencode", "command")
                      and not missing,
        "apiConfigured": not missing_for(cfg, "api"),
        "apiMissing": missing_for(cfg, "api"),
        "opencodeConfigured": not missing_for(cfg, "opencode"),
        "opencodeMissing": missing_for(cfg, "opencode"),
        "opencodeModel": opencode_model(cfg),
        "opencodeKeyPresent": bool(opencode_key()),
        "opencodeKeyFile": OPENCODE_KEY_FILE,
        "opencode": {
            "model": opencode_model(cfg),
            "keyPresent": bool(opencode_key()),
            "keyFile": OPENCODE_KEY_FILE,
            "endpoint": OPENCODE_CHAT_URL,
        },
        "commandConfigured": not missing_for(cfg, "command"),
        "model": str(cfg.get("moonApiModel") or ""),
        "endpoint": str(cfg.get("moonApiEndpoint") or ""),
        "command": str(cfg.get("moonCommand") or ""),
        "keyPresent": bool(api_key(cfg)),
        "keyFile": str(cfg.get("moonApiKeyFile")
                       or DEFAULTS["moonApiKeyFile"]),
        "keyFileMode": ("%04o" % key_mode) if key_mode is not None else "",
        "pending": len(inbox),
        "pendingIds": [m.get("id", "") for m in inbox],
        "oldestPendingAt": int(inbox[0].get("ts") or 0) if inbox else 0,
        "typing": typing,
        "typingIds": typing_ids if typing else [],
        "lastSeenAt": int(presence.get("lastSeenAt") or 0),
        "historyCount": len(history),
        "historyPath": HISTORY,
        "inboxPath": INBOX,
    }


def chat_messages(cfg, history):
    # Persona da Moon como system (a mesma nos backends de outra IA).
    system = cfg.get("moonSystemPrompt") or DEFAULT_SYSTEM
    msgs = [{"role": "system", "content": system}]
    for m in history[-20:]:
        if m.get("role") in ("user", "assistant"):
            msgs.append({"role": m["role"], "content": m["text"]})
    return msgs


def chat_content(data):
    content = data["choices"][0]["message"]["content"]
    if isinstance(content, list):
        content = "".join(
            str(part.get("text") or "") if isinstance(part, dict) else str(part)
            for part in content)
    return str(content).strip()


def call_api(cfg, history):
    endpoint = str(cfg["moonApiEndpoint"]).rstrip("/")
    body = json.dumps({"model": cfg["moonApiModel"],
                       "messages": chat_messages(cfg, history),
                       "temperature": 0.7}).encode()
    req = urllib.request.Request(
        endpoint + "/chat/completions", data=body, method="POST",
        headers={"Content-Type": "application/json",
                 "Authorization": "Bearer " + api_key(cfg)})
    with urllib.request.urlopen(req, timeout=120) as r:
        data = json.load(r)
    return chat_content(data)


def call_opencode(cfg, history):
    # Endpoint fixo do OpenCode; modelo e chave sao do usuario. Se o
    # gratuito recusar cliente externo, o erro sobe e quem chama traduz
    # pelo codigo -- nada de fingir que respondeu.
    body = json.dumps({"model": opencode_model(cfg),
                       "messages": chat_messages(cfg, history),
                       "temperature": 0.7}).encode()
    req = urllib.request.Request(
        OPENCODE_CHAT_URL, data=body, method="POST",
        headers={"Content-Type": "application/json",
                 "Authorization": "Bearer " + opencode_key()})
    with urllib.request.urlopen(req, timeout=120) as r:
        data = json.load(r)
    return chat_content(data)


def call_command(cfg, text, msg_id=""):
    env = dict(os.environ, MOON_HISTORY_FILE=HISTORY,
               MOON_MESSAGE_ID=msg_id)
    p = subprocess.run(cfg["moonCommand"], shell=True, input=text,
                       capture_output=True, text=True, timeout=180, env=env)
    if p.returncode != 0:
        raise RuntimeError((p.stderr or p.stdout or "comando falhou").strip()[:300])
    return p.stdout.strip()


OPENCODE_ERRORS = {
    "opencode-limit": "Limite diário do OpenCode atingido. "
                      "Tenta amanhã ou volta pra ponte comigo em Configurar.",
    "opencode-auth": "Chave do OpenCode inválida. "
                     "Confere a chave em Configurar.",
    "opencode-refused": "O OpenCode recusou o modelo gratuito fora do "
                        "app dele, como a documentação avisa. Volta pra "
                        "ponte comigo ou usa um modelo pago em Configurar.",
    "opencode-network": "Sem conexão com o OpenCode. "
                        "Confere a internet e tenta de novo.",
    "opencode-model-not-found": "Esse modelo não está na lista atual "
                                "do OpenCode. Troca o modelo e testa "
                                "de novo.",
}


def _http_body(exc):
    try:
        raw = exc.read()
    except Exception:
        return ""
    if isinstance(raw, bytes):
        return raw.decode("utf-8", "replace")[:2000]
    return str(raw or "")[:2000]


def error_code(exc, backend=""):
    if backend == "opencode":
        if isinstance(exc, urllib.error.HTTPError):
            body = _http_body(exc)
            if exc.code == 429 or "FreeUsageLimitError" in body:
                return "opencode-limit"
            if exc.code == 401:
                return "opencode-auth"
            if exc.code == 403 or "require OpenCode" in body \
                    or "requires OpenCode" in body \
                    or "Free-tier" in body:
                return "opencode-refused"
            return "opencode-http"
        if isinstance(exc, (urllib.error.URLError, TimeoutError,
                            ConnectionError)):
            return "opencode-network"
        return "opencode-error"
    if isinstance(exc, urllib.error.HTTPError):
        if exc.code in (401, 403):
            return "api-auth"
        if exc.code == 404:
            return "api-not-found"
        if exc.code == 429:
            return "api-rate-limit"
        return "api-http"
    if isinstance(exc, (urllib.error.URLError, TimeoutError, ConnectionError)):
        return "api-network"
    if isinstance(exc, subprocess.TimeoutExpired):
        return "command-timeout"
    return "backend-error"


def cmd_send(text):
    text = text.strip()
    if not text:
        print(json.dumps({"ok": False, "code": "empty",
                          "error": "mensagem vazia"}))
        return
    cfg = load_settings()
    backend = backend_of(cfg)
    missing = missing_for(cfg, backend)
    msg = {"id": new_id(), "role": "user", "text": text,
           "ts": int(time.time())}
    with Locked():
        append(HISTORY, msg)
        history = read_jsonl(HISTORY)
    if backend == "bridge":
        with Locked():
            append(INBOX, {"id": msg["id"], "text": text, "ts": msg["ts"]})
        print(json.dumps({"ok": True, "status": "queued", "id": msg["id"],
                          "backend": backend}, ensure_ascii=False))
        return
    if missing:
        print(json.dumps({"ok": False, "status": "error", "id": msg["id"],
                          "backend": backend, "code": "incomplete",
                          "missing": missing,
                          "error": "backend nao configurado por completo"},
                         ensure_ascii=False))
        return
    try:
        if backend == "api":
            reply = call_api(cfg, history)
        elif backend == "opencode":
            reply = call_opencode(cfg, history)
        else:
            reply = call_command(cfg, text, msg["id"])
        if not reply:
            raise RuntimeError("resposta vazia")
    except Exception as e:
        code = error_code(e, backend)
        error = OPENCODE_ERRORS.get(code) if backend == "opencode" else None
        print(json.dumps({"ok": False, "status": "error", "id": msg["id"],
                          "backend": backend, "code": code,
                          "error": error or str(e)[:300]},
                         ensure_ascii=False))
        return
    with Locked():
        append(HISTORY, {"id": new_id(), "role": "assistant", "text": reply,
                         "ts": int(time.time()), "reply_to": msg["id"]})
    print(json.dumps({"ok": True, "status": "answered", "id": msg["id"],
                      "backend": backend}, ensure_ascii=False))


def cmd_reply(reply_id, text):
    text = text.strip()
    if not text:
        print(json.dumps({"ok": False, "code": "empty",
                          "error": "resposta vazia"}))
        return
    with Locked():
        inbox = read_jsonl(INBOX)
        if not reply_id and inbox:
            reply_id = inbox[0]["id"]
        if reply_id and not any(m.get("id") == reply_id for m in inbox):
            # Outro worker ja respondeu: nao duplica a bolha.
            print(json.dumps({"ok": True, "status": "already-answered",
                              "reply_to": reply_id,
                              "pending": len(inbox)}, ensure_ascii=False))
            return
        append(HISTORY, {"id": new_id(), "role": "assistant", "text": text,
                         "ts": int(time.time()), "reply_to": reply_id or ""})
        rest = [m for m in inbox if m.get("id") != reply_id]
        with open(INBOX + ".tmp", "w", encoding="utf-8") as f:
            for m in rest:
                f.write(json.dumps(m, ensure_ascii=False) + "\n")
        os.replace(INBOX + ".tmp", INBOX)
        presence = read_presence()
        ids = [i for i in (presence.get("typingIds") or [])
               if i != reply_id]
        write_presence({"typingIds": ids,
                        "typingAt": int(time.time()) if ids else 0,
                        "lastSeenAt": int(time.time())})
    print(json.dumps({"ok": True, "status": "answered",
                      "reply_to": reply_id or "",
                      "pending": len(rest)}, ensure_ascii=False))


def cmd_requeue():
    with Locked():
        history = read_jsonl(HISTORY)
        inbox = read_jsonl(INBOX)
        answered = {m.get("reply_to") for m in history
                    if m.get("role") == "assistant"}
        queued = {m.get("id") for m in inbox}
        added = []
        for m in history:
            if (m.get("role") == "user" and m.get("id") not in answered
                    and m.get("id") not in queued):
                item = {"id": m["id"], "text": m.get("text", ""),
                        "ts": m.get("ts", int(time.time()))}
                append(INBOX, item)
                added.append(m["id"])
    print(json.dumps({"ok": True, "added": added,
                      "pending": len(read_jsonl(INBOX))},
                     ensure_ascii=False))


def cmd_typing(reply_id):
    with Locked():
        inbox = read_jsonl(INBOX)
        ids = [reply_id] if reply_id else [m.get("id", "") for m in inbox]
        ids = [i for i in ids if i]
        write_presence({"typingIds": ids, "typingAt": int(time.time()),
                        "lastSeenAt": int(time.time())})
    print(json.dumps({"ok": True, "typing": bool(ids), "typingIds": ids},
                     ensure_ascii=False))


def cmd_doctor():
    cfg = load_settings()
    status = status_data(cfg)
    checks = []
    backend = status["backend"]

    def check(cid, ok, detail=""):
        checks.append({"id": cid, "ok": bool(ok), "detail": detail})

    check("state", os.access(STATE_DIR, os.W_OK), STATE_DIR)
    if backend == "bridge":
        check("bridge", True, "fila local pronta")
    elif backend == "api":
        for item in ("endpoint", "model", "key"):
            check(item, item not in status["missing"])
        if not status["missing"]:
            endpoint = str(cfg["moonApiEndpoint"]).rstrip("/")
            req = urllib.request.Request(
                endpoint + "/models", method="GET",
                headers={"Authorization": "Bearer " + api_key(cfg)})
            try:
                with urllib.request.urlopen(req, timeout=15) as r:
                    data = json.load(r)
                models = [str(m.get("id") or "")
                          for m in (data.get("data") or [])
                          if isinstance(m, dict)]
                check("api", True, endpoint)
                if models:
                    check("model-available",
                          str(cfg["moonApiModel"]) in models,
                          str(cfg["moonApiModel"]))
            except Exception as e:
                check("api", False, str(e)[:240])
                status["code"] = error_code(e)
    elif backend == "opencode":
        # So confere chave + lista de modelos (GET): nao envia chat,
        # nao gasta o limite diario e nao prova que o gratuito aceita
        # este cliente -- a UI diz isso.
        for item in ("model", "key"):
            check(item, item not in status["missing"])
        if not status["missing"]:
            req = urllib.request.Request(
                OPENCODE_MODELS_URL, method="GET",
                headers={"Authorization": "Bearer " + opencode_key()})
            try:
                with urllib.request.urlopen(req, timeout=15) as r:
                    data = json.load(r)
                models = [str(m.get("id") or "")
                          for m in (data.get("data") or [])
                          if isinstance(m, dict)]
                check("opencode", True, OPENCODE_MODELS_URL)
                if models:
                    available = opencode_model(cfg) in models
                    check("model-available", available,
                          opencode_model(cfg))
                    if not available:
                        status["code"] = "opencode-model-not-found"
            except Exception as e:
                check("opencode", False, str(e)[:240])
                status["code"] = error_code(e, "opencode")
    elif backend == "command":
        command = str(cfg.get("moonCommand") or "").strip()
        check("command", bool(command), command)
        if command:
            try:
                first = shlex.split(command)[0]
            except Exception:
                first = ""
            found = bool(first and (shutil.which(first)
                                    or os.access(os.path.expanduser(first),
                                                 os.X_OK)))
            check("command-executable", found, first)
    status["checks"] = checks
    status["ok"] = all(c["ok"] for c in checks)
    print(json.dumps(status, ensure_ascii=False))


def write_key_file(path, key):
    directory = os.path.dirname(path)
    if directory:
        os.makedirs(directory, mode=0o700, exist_ok=True)
        try:
            os.chmod(directory, 0o700)
        except Exception:
            pass
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, (key + "\n").encode())
    finally:
        os.close(fd)
    os.chmod(path, 0o600)


def cmd_set_key(text, opencode=False):
    key = text.strip()
    if not key:
        print(json.dumps({"ok": False, "code": "empty-key"}))
        return
    if opencode:
        write_key_file(opencode_key_path(), key)
        print(json.dumps({"ok": True, "backend": "opencode",
                          "keyPresent": True,
                          "opencodeKeyPresent": True,
                          "keyFile": OPENCODE_KEY_FILE},
                         ensure_ascii=False))
        return
    cfg = load_settings()
    write_key_file(key_path(cfg), key)
    print(json.dumps({"ok": True, "keyPresent": True,
                      "keyFile": cfg.get("moonApiKeyFile")},
                     ensure_ascii=False))


def cmd_clear_key(opencode=False):
    if opencode:
        try:
            os.remove(opencode_key_path())
        except FileNotFoundError:
            pass
        present = bool(opencode_key())
        print(json.dumps({"ok": True, "backend": "opencode",
                          "keyPresent": present,
                          "opencodeKeyPresent": present},
                         ensure_ascii=False))
        return
    cfg = load_settings()
    try:
        os.remove(key_path(cfg))
    except FileNotFoundError:
        pass
    print(json.dumps({"ok": True, "keyPresent": bool(api_key(cfg))},
                     ensure_ascii=False))


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"
    if cmd == "send":
        if len(argv) > 3 and argv[2] == "--urlenc":
            cmd_send(urllib.parse.unquote(argv[3]))
        else:
            cmd_send(sys.stdin.read())
    elif cmd == "reply":
        rid = ""
        if len(argv) > 3 and argv[2] == "--id":
            rid = argv[3]
        cmd_reply(rid, sys.stdin.read())
    elif cmd == "typing":
        rid = ""
        if len(argv) > 3 and argv[2] == "--id":
            rid = argv[3]
        cmd_typing(rid)
    elif cmd == "requeue":
        cmd_requeue()
    elif cmd == "inbox":
        ensure_state()
        print(json.dumps({"messages": read_jsonl(INBOX)},
                         ensure_ascii=False))
    elif cmd == "history":
        ensure_state()
        pending = {m.get("id") for m in read_jsonl(INBOX)}
        messages = []
        for m in read_jsonl(HISTORY):
            item = dict(m)
            item["pending"] = item.get("id") in pending
            messages.append(item)
        print(json.dumps({"messages": messages}, ensure_ascii=False))
    elif cmd == "doctor" or cmd == "test":
        cmd_doctor()
    elif cmd == "set-key":
        cmd_set_key(sys.stdin.read(), opencode="--opencode" in argv[2:])
    elif cmd == "clear-key":
        cmd_clear_key(opencode="--opencode" in argv[2:])
    elif cmd == "clear":
        with Locked():
            open(HISTORY, "w").close()
            open(INBOX, "w").close()
            write_presence({"typingIds": [], "typingAt": 0,
                            "lastSeenAt": int(time.time())})
        print(json.dumps({"ok": True}))
    else:
        print(json.dumps(status_data(), ensure_ascii=False))


if __name__ == "__main__":
    main(sys.argv)
