#!/usr/bin/env python3
"""Grava config/settings.json com seguranca.

Le o payload JSON do stdin, mescla no arquivo atual (chaves
desconhecidas preservadas) e grava atomicamente:
  - lock exclusivo (flock) serializa gravacoes concorrentes;
  - tmp unico por processo + fsync + os.replace (nunca parcial);
  - settings.json.bak guarda a ultima versao boa;
  - arquivo atual corrompido e isolado em
    settings.json.corrupt-<timestamp> e a base volta a ser o
    settings.json.bak (ultima versao boa), nao o vazio -- senao a
    gravacao seguinte apagava as preferencias e ainda sobrescrevia
    o backup bom (revisao Claude, 2026-12-29).
Saida: JSON {"ok": true} ou {"ok": true, "recovered": "<arquivo>",
"recoveredKind": "corrupt-backup" | "corrupt-no-backup" |
"missing-backup"} -- o aviso na UI nao pode dizer que restaurou
backup quando nao havia .bak bom (revisao Claude v3).
Com --reset: apaga settings.json E settings.json.bak (restaurar
padroes de verdade; apagar so o settings trazia o backup de
volta na gravacao seguinte). Saida {"ok": true, "reset": true}.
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


def reset():
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    with open(SETTINGS + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        for path in (SETTINGS, SETTINGS + ".bak"):
            try:
                os.unlink(path)
            except FileNotFoundError:
                pass
    print(json.dumps({"ok": True, "reset": True}))
    return 0


def main():
    if "--reset" in sys.argv[1:]:
        return reset()
    try:
        payload = json.load(sys.stdin)
        if not isinstance(payload, dict):
            raise ValueError("payload nao e objeto JSON")
    except Exception as exc:
        print(json.dumps({"ok": False, "error": f"payload: {exc}"}))
        return 1
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    recovered = None
    recovered_kind = None
    with open(SETTINGS + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        def load_dict(path):
            with open(path) as fh:
                data = json.load(fh)
            if not isinstance(data, dict):
                raise ValueError("settings nao e objeto JSON")
            return data

        current = {}
        if os.path.exists(SETTINGS):
            try:
                current = load_dict(SETTINGS)
            except Exception:
                recovered = SETTINGS + ".corrupt-" + time.strftime(
                    "%Y%m%d-%H%M%S")
                shutil.move(SETTINGS, recovered)
                # Restaura a ultima versao boa como base; payload
                # (mudanca que disparou a gravacao) entra por cima.
                try:
                    current = load_dict(SETTINGS + ".bak")
                    recovered_kind = "corrupt-backup"
                except Exception:
                    current = {}
                    recovered_kind = "corrupt-no-backup"
        elif os.path.exists(SETTINGS + ".bak"):
            # settings sumiu mas o backup existe: mesma recuperacao.
            try:
                current = load_dict(SETTINGS + ".bak")
                recovered = SETTINGS + ".bak"
                recovered_kind = "missing-backup"
            except Exception:
                current = {}
        current.update(payload)
        tmp = f"{SETTINGS}.tmp-{os.getpid()}"
        try:
            with open(tmp, "w") as fh:
                json.dump(current, fh, indent=2, ensure_ascii=False)
                fh.write("\n")
                fh.flush()
                os.fsync(fh.fileno())
            # .bak so e atualizado a partir de um settings valido:
            # nunca sobrescrever o backup bom com arquivo ruim.
            if os.path.exists(SETTINGS):
                try:
                    load_dict(SETTINGS)
                    shutil.copyfile(SETTINGS, SETTINGS + ".bak")
                except Exception:
                    pass
            os.replace(tmp, SETTINGS)
        finally:
            if os.path.exists(tmp):
                os.unlink(tmp)
    out = {"ok": True}
    if recovered:
        out["recovered"] = os.path.basename(recovered)
        out["recoveredKind"] = recovered_kind
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
