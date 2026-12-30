#!/usr/bin/env python3
"""Prateleira de arquivos da Sirius: guardar, copiar caminho, KDE Connect.

Guardar e por referencia, nao copia: a prateleira lembra os caminhos
soltados nela (manifest JSON em ~/.local/share/sirius-shell/shelf.json,
sobrescrevivel com SIRIUS_SHELF_FILE para testes). Arquivo apagado depois
aparece como ausente e sai com prune, nunca some em silencio.

Uso (sempre JSON em stdout, exit 0 ok / 1 erro honesto):
  shelf.py status                 itens + dispositivos KDE Connect
  shelf.py add CAMINHO...         guarda (dedupe, teto de 50)
  shelf.py remove CAMINHO         tira um
  shelf.py clear                  esvazia
  shelf.py prune                  tira os que nao existem mais
  shelf.py copy-path CAMINHO...   wl-copy via stdin (sem shell)
  shelf.py send [--device ID] CAMINHO...
                                  kdeconnect-cli --share por arquivo

Sem shell=True em nada: caminho com espaco, aspas ou $(...) e dado,
nunca comando. Diretorio pode guardar e copiar caminho, mas nao envia
pelo KDE Connect (ele compartilha arquivo); o erro diz isso.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

MAX_ITEMS = 50


def shelf_file():
    env = os.environ.get("SIRIUS_SHELF_FILE")
    if env:
        return Path(env)
    base = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
    return Path(base) / "sirius-shell" / "shelf.json"


def load():
    try:
        data = json.loads(shelf_file().read_text(encoding="utf-8"))
        items = data.get("items", []) if isinstance(data, dict) else []
        return [i for i in items if isinstance(i, dict) and i.get("path")]
    except (OSError, ValueError):
        return []


def save(items):
    f = shelf_file()
    f.parent.mkdir(parents=True, exist_ok=True)
    tmp = f.with_suffix(".tmp")
    tmp.write_text(json.dumps({"items": items}, ensure_ascii=False),
                   encoding="utf-8")
    tmp.replace(f)


def describe(item):
    p = Path(item["path"])
    try:
        st = p.stat()
        size, is_dir, exists = st.st_size, p.is_dir(), True
    except OSError:
        size, is_dir, exists = item.get("size", 0), item.get("isDir", False), False
    return {"path": item["path"], "name": p.name or item["path"],
            "size": size, "isDir": is_dir, "exists": exists,
            "addedAt": item.get("addedAt", 0)}


def norm(raw):
    return str(Path(raw).expanduser().absolute())


# ---- KDE Connect -------------------------------------------------------
# kdeconnect-cli --list-devices imprime linhas do tipo:
#   - Nome do aparelho: 0123456789abcdef (paired and reachable)
#   - Outro: fedcba9876543210 (paired)
# O parse aceita variacao de texto entre versoes: nome, id hex e os
# marcadores paired/reachable quando presentes.
DEVICE_RE = re.compile(
    r"^\s*-\s*(?P<name>.+?):\s*(?P<id>[0-9a-fA-F_-]{8,})\s*"
    r"(?:\((?P<flags>[^)]*)\))?\s*$")


def kde_devices():
    exe = shutil.which("kdeconnect-cli")
    if not exe:
        return {"available": False, "devices": []}
    try:
        r = subprocess.run([exe, "--list-devices"], capture_output=True,
                           text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return {"available": True, "devices": []}
    devices = []
    for line in (r.stdout or "").splitlines():
        m = DEVICE_RE.match(line)
        if not m:
            continue
        flags = (m.group("flags") or "").lower()
        devices.append({"id": m.group("id"), "name": m.group("name").strip(),
                        "paired": "paired" in flags,
                        "reachable": "reachable" in flags})
    return {"available": True, "devices": devices}


def reachable_devices(kde):
    return [d for d in kde["devices"] if d["paired"] and d["reachable"]]


# ---- comandos ----------------------------------------------------------
def out(obj, code=0):
    print(json.dumps(obj, ensure_ascii=False))
    return code


def cmd_status():
    return out({"ok": True, "items": [describe(i) for i in load()],
                "kdeconnect": kde_devices()})


def cmd_add(paths):
    if not paths:
        return out({"ok": False, "error": "no-paths"}, 1)
    items = load()
    known = {i["path"] for i in items}
    added, rejected = [], []
    for raw in paths:
        p = norm(raw)
        if not Path(p).exists():
            rejected.append({"path": p, "error": "missing"})
            continue
        if p in known:
            continue
        known.add(p)
        d = describe({"path": p})
        items.append({"path": p, "size": d["size"], "isDir": d["isDir"],
                      "addedAt": int(time.time())})
        added.append(p)
    trimmed = items[-MAX_ITEMS:]
    save(trimmed)
    return out({"ok": True, "added": added, "rejected": rejected,
                "items": [describe(i) for i in trimmed]},
               1 if rejected and not added else 0)


def cmd_remove(paths):
    drop = {norm(p) for p in paths}
    items = [i for i in load() if i["path"] not in drop]
    save(items)
    return out({"ok": True, "items": [describe(i) for i in items]})


def cmd_clear():
    save([])
    return out({"ok": True, "items": []})


def cmd_prune():
    items = [i for i in load() if Path(i["path"]).exists()]
    save(items)
    return out({"ok": True, "items": [describe(i) for i in items]})


def cmd_copy_path(paths):
    if not paths:
        return out({"ok": False, "error": "no-paths"}, 1)
    exe = shutil.which("wl-copy")
    if not exe:
        return out({"ok": False, "error": "wl-copy-missing"}, 1)
    text = "\n".join(norm(p) for p in paths)
    try:
        # wl-copy fica servindo a selecao em background; o processo
        # pai sai na hora. stdin fechado, sem argumento com o caminho.
        subprocess.run([exe], input=text, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return out({"ok": False, "error": "wl-copy-failed"}, 1)
    return out({"ok": True, "copied": text})


def cmd_send(args):
    device = None
    paths = []
    i = 0
    while i < len(args):
        if args[i] == "--device" and i + 1 < len(args):
            device = args[i + 1]
            i += 2
        else:
            paths.append(args[i])
            i += 1
    if not paths:
        return out({"ok": False, "error": "no-paths"}, 1)
    files, rejected = [], []
    for raw in paths:
        p = Path(norm(raw))
        if not p.exists():
            rejected.append({"path": str(p), "error": "missing"})
        elif p.is_dir():
            rejected.append({"path": str(p), "error": "is-dir"})
        else:
            files.append(str(p))
    if not files:
        return out({"ok": False, "error": "nothing-to-send",
                    "rejected": rejected}, 1)
    kde = kde_devices()
    if not kde["available"]:
        return out({"ok": False, "error": "kdeconnect-missing",
                    "rejected": rejected}, 1)
    targets = reachable_devices(kde)
    if device:
        targets = [d for d in targets if d["id"] == device]
        if not targets:
            return out({"ok": False, "error": "device-unreachable",
                        "rejected": rejected}, 1)
    elif len(targets) != 1:
        # Zero: nada pra onde mandar. Varios: quem escolhe e a UI,
        # nunca um chute silencioso pro primeiro da lista.
        return out({"ok": False,
                    "error": "no-device" if not targets else "choose-device",
                    "devices": targets, "rejected": rejected}, 1)
    target = targets[0]
    exe = shutil.which("kdeconnect-cli")
    sent, failed = [], []
    for f in files:
        try:
            r = subprocess.run([exe, "--device", target["id"],
                                "--share", f],
                               capture_output=True, text=True, timeout=30)
            ok = r.returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            ok = False
        (sent if ok else failed).append(f)
    return out({"ok": bool(sent) and not failed, "device": target,
                "sent": sent, "failed": failed, "rejected": rejected},
               0 if sent and not failed else 1)


def main(argv):
    if not argv:
        return out({"ok": False, "error": "usage"}, 1)
    cmd, args = argv[0], argv[1:]
    if cmd == "status":
        return cmd_status()
    if cmd == "add":
        return cmd_add(args)
    if cmd == "remove":
        return cmd_remove(args)
    if cmd == "clear":
        return cmd_clear()
    if cmd == "prune":
        return cmd_prune()
    if cmd == "copy-path":
        return cmd_copy_path(args)
    if cmd == "send":
        return cmd_send(args)
    return out({"ok": False, "error": "unknown-command"}, 1)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
