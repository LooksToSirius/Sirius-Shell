#!/usr/bin/env python3
"""Grava config/settings.json com seguranca.

Le o payload JSON do stdin, mescla no arquivo atual (chaves
desconhecidas preservadas) e grava atomicamente:
  - lock exclusivo (flock) serializa gravacoes concorrentes;
  - tmp unico por processo + fsync + os.replace (nunca parcial);
  - settings.json.bak guarda a ultima versao boa;
  - arquivo atual corrompido e isolado em
    settings.json.corrupt-<timestamp> e um novo e criado do payload,
    em vez de toda gravacao futura falhar calada.
Saida: JSON {"ok": true} ou {"ok": true, "recovered": "<arquivo>"}.
Erro: JSON {"ok": false, "error": "..."} e exit 1.
"""
import fcntl
import json
import os
import shutil
import sys
import time

SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config", "settings.json")


def main():
    try:
        payload = json.load(sys.stdin)
        if not isinstance(payload, dict):
            raise ValueError("payload nao e objeto JSON")
    except Exception as exc:
        print(json.dumps({"ok": False, "error": f"payload: {exc}"}))
        return 1
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    recovered = None
    with open(SETTINGS + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        current = {}
        if os.path.exists(SETTINGS):
            try:
                with open(SETTINGS) as fh:
                    current = json.load(fh)
                if not isinstance(current, dict):
                    raise ValueError("settings nao e objeto JSON")
            except Exception:
                recovered = SETTINGS + ".corrupt-" + time.strftime(
                    "%Y%m%d-%H%M%S")
                shutil.move(SETTINGS, recovered)
                current = {}
        current.update(payload)
        tmp = f"{SETTINGS}.tmp-{os.getpid()}"
        try:
            with open(tmp, "w") as fh:
                json.dump(current, fh, indent=2, ensure_ascii=False)
                fh.write("\n")
                fh.flush()
                os.fsync(fh.fileno())
            if os.path.exists(SETTINGS):
                shutil.copyfile(SETTINGS, SETTINGS + ".bak")
            os.replace(tmp, SETTINGS)
        finally:
            if os.path.exists(tmp):
                os.unlink(tmp)
    out = {"ok": True}
    if recovered:
        out["recovered"] = os.path.basename(recovered)
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
