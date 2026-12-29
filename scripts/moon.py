#!/usr/bin/env python3
# Backend da Moon na Sirius Shell.
#
# Tres caminhos, nesta ordem no modo "auto":
#   1. API compativel com OpenAI (endpoint + modelo + chave), se configurada
#   2. Comando local (moonCommand), recebe a mensagem no stdin
#   3. Ponte por arquivo: a mensagem entra na fila (inbox.jsonl) e a Moon
#      de verdade responde depois com `moon.py reply` (via SSH, por exemplo)
#
# Historico persistido em ~/.local/state/sirius-shell/moon/history.jsonl
# (uma mensagem JSON por linha: id, role, text, ts, reply_to opcional).
# Configuracao vem do settings.json da shell (chaves moon*); a chave da API
# NUNCA fica no settings.json (ele vai pro git): vem da variavel de ambiente
# MOON_API_KEY/OPENAI_API_KEY ou do arquivo apontado por moonApiKeyFile
# (padrao ~/.config/sirius-shell/moon.key, chmod 600).
#
# Uso:
#   moon.py send --urlenc <texto>   # painel usa assim (sem stdin no QML)
#   moon.py send                    # texto no stdin
#   moon.py reply [--id ID]         # resposta no stdin (ponte)
#   moon.py history                 # {"messages": [...]}
#   moon.py status                  # backend efetivo, fila, etc.
#   moon.py clear                   # limpa historico e fila
import fcntl
import json
import os
import secrets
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
    try:
        with open(SETTINGS, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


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


def api_key(cfg):
    for var in ("MOON_API_KEY", "OPENAI_API_KEY"):
        if os.environ.get(var):
            return os.environ[var].strip()
    path = os.path.expanduser(
        cfg.get("moonApiKeyFile") or "~/.config/sirius-shell/moon.key")
    try:
        with open(path, encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return ""


def backend_of(cfg):
    mode = (cfg.get("moonBackend") or "auto").strip()
    api_ready = bool(cfg.get("moonApiEndpoint") and cfg.get("moonApiModel")
                     and api_key(cfg))
    cmd_ready = bool((cfg.get("moonCommand") or "").strip())
    if mode == "api":
        return "api" if api_ready else "api-incompleta"
    if mode == "command":
        return "command" if cmd_ready else "command-incompleto"
    if mode == "bridge":
        return "bridge"
    if api_ready:
        return "api"
    if cmd_ready:
        return "command"
    return "bridge"


def call_api(cfg, history):
    endpoint = cfg["moonApiEndpoint"].rstrip("/")
    system = cfg.get("moonSystemPrompt") or DEFAULT_SYSTEM
    msgs = [{"role": "system", "content": system}]
    for m in history[-20:]:
        if m.get("role") in ("user", "assistant"):
            msgs.append({"role": m["role"], "content": m["text"]})
    body = json.dumps({"model": cfg["moonApiModel"], "messages": msgs,
                       "temperature": 0.7}).encode()
    req = urllib.request.Request(
        endpoint + "/chat/completions", data=body, method="POST",
        headers={"Content-Type": "application/json",
                 "Authorization": "Bearer " + api_key(cfg)})
    with urllib.request.urlopen(req, timeout=120) as r:
        data = json.load(r)
    return data["choices"][0]["message"]["content"].strip()


def call_command(cfg, text):
    env = dict(os.environ, MOON_HISTORY_FILE=HISTORY)
    p = subprocess.run(cfg["moonCommand"], shell=True, input=text,
                       capture_output=True, text=True, timeout=180, env=env)
    if p.returncode != 0:
        raise RuntimeError((p.stderr or p.stdout or "comando falhou").strip()[:300])
    return p.stdout.strip()


def cmd_send(text):
    text = text.strip()
    if not text:
        print(json.dumps({"ok": False, "error": "mensagem vazia"}))
        return
    cfg = load_settings()
    backend = backend_of(cfg)
    msg = {"id": new_id(), "role": "user", "text": text, "ts": int(time.time())}
    with Locked():
        append(HISTORY, msg)
        history = read_jsonl(HISTORY)
    if backend == "bridge":
        with Locked():
            append(INBOX, {"id": msg["id"], "text": text, "ts": msg["ts"]})
        print(json.dumps({"ok": True, "status": "queued", "id": msg["id"],
                          "backend": backend}, ensure_ascii=False))
        return
    if backend.endswith("-incompleta") or backend.endswith("-incompleto"):
        print(json.dumps({"ok": False, "status": "error", "id": msg["id"],
                          "backend": backend,
                          "error": "backend nao configurado por completo"},
                         ensure_ascii=False))
        return
    try:
        reply = (call_api(cfg, history) if backend == "api"
                 else call_command(cfg, text))
        if not reply:
            raise RuntimeError("resposta vazia")
    except Exception as e:
        print(json.dumps({"ok": False, "status": "error", "id": msg["id"],
                          "backend": backend, "error": str(e)[:300]},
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
        print(json.dumps({"ok": False, "error": "resposta vazia"}))
        return
    with Locked():
        inbox = read_jsonl(INBOX)
        if not reply_id and inbox:
            reply_id = inbox[0]["id"]
        append(HISTORY, {"id": new_id(), "role": "assistant", "text": text,
                         "ts": int(time.time()), "reply_to": reply_id or ""})
        rest = [m for m in inbox if m["id"] != reply_id]
        with open(INBOX + ".tmp", "w", encoding="utf-8") as f:
            for m in rest:
                f.write(json.dumps(m, ensure_ascii=False) + "\n")
        os.replace(INBOX + ".tmp", INBOX)
    print(json.dumps({"ok": True, "reply_to": reply_id or "",
                      "pending": len(rest)}, ensure_ascii=False))


def cmd_status():
    cfg = load_settings()
    ensure_state()
    print(json.dumps({
        "backend": backend_of(cfg),
        "mode": cfg.get("moonBackend") or "auto",
        "apiConfigured": bool(cfg.get("moonApiEndpoint")
                              and cfg.get("moonApiModel") and api_key(cfg)),
        "model": cfg.get("moonApiModel") or "",
        "endpoint": cfg.get("moonApiEndpoint") or "",
        "command": cfg.get("moonCommand") or "",
        "pending": len(read_jsonl(INBOX)),
        "historyPath": HISTORY,
    }, ensure_ascii=False))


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
    elif cmd == "history":
        ensure_state()
        print(json.dumps({"messages": read_jsonl(HISTORY)},
                         ensure_ascii=False))
    elif cmd == "clear":
        with Locked():
            open(HISTORY, "w").close()
            open(INBOX, "w").close()
        print(json.dumps({"ok": True}))
    else:
        cmd_status()


if __name__ == "__main__":
    main(sys.argv)
