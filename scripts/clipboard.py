#!/usr/bin/env python3
"""Historico de clipboard da Sirius, com privacidade de verdade.

Substitui o uso cru do cliphist (que guardava tudo, inclusive senha
copiada, sem limite e sem prazo). Aqui:

- Senha, token, chave e cartao NAO entram no historico. O filtro roda
  na captura (store), antes de gravar qualquer byte.
- Limites duros: 50 itens nao fixados, 20 fixados, 64 KiB por item,
  1 MiB no total nao fixado. Item maior e recusado, nao truncado em
  silencio (truncar fingiria que a copia esta inteira).
- Arquivo de estado com permissao 0600 em diretorio 0700.
- Copiar de volta vai por stdin do wl-copy, nunca por argv (argv
  aparece no ps pra qualquer usuario da maquina).
- Item fixado antigo (clipboard-pins.json) e importado uma vez; se
  parecer segredo, entra mascarado na UI e o usuario apaga se quiser.
  Historico antigo do cliphist so entra via import-cliphist explicito,
  passando pelo mesmo filtro.

Comandos (uma linha JSON por comando, exceto store):
  store            le stdin (wl-paste --watch), filtra e grava
  list             itens com metadados e previa de uma linha
  copy <id>        manda o texto pro wl-copy via stdin
  copy-latest      copia o item nao fixado mais recente
  delete <id>      apaga um item
  clear            apaga nao fixados (fixados ficam)
  pin <id>         fixa/desfixa
  ensure-watcher   sobe o wl-paste --watch se nao estiver rodando
  import-cliphist  importa o historico antigo filtrando segredo
"""
import hashlib
import json
import math
import os
import re
import subprocess
import sys
import time
import uuid

MAX_ITEMS = 50
MAX_PINS = 20
MAX_ITEM_BYTES = 64 * 1024
MAX_TOTAL_BYTES = 1024 * 1024
MAX_IMAGE_BYTES = 4 * 1024 * 1024
MAX_IMAGE_TOTAL_BYTES = 16 * 1024 * 1024
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
PREVIEW_CHARS = 140


def state_dir():
    d = os.environ.get("SIRIUS_STATE_DIR") or os.path.join(
        os.path.expanduser("~"), ".local", "state", "sirius-shell")
    os.makedirs(d, mode=0o700, exist_ok=True)
    try:
        os.chmod(d, 0o700)
    except OSError:
        pass
    return d


def store_path():
    return os.path.join(state_dir(), "clipboard.json")


def load():
    try:
        with open(store_path(), encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict) and isinstance(data.get("items"), list):
            return data
    except (OSError, ValueError):
        pass
    return {"items": [], "pins_imported": False}


def save(data):
    path = store_path()
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False), flush=True)


# ---------- privacidade: o que nunca entra ----------
_SECRET_PATTERNS = [
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    re.compile(r"\bAKIA[0-9A-Z]{16}\b"),                      # AWS key id
    re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}\b"),            # GitHub token
    re.compile(r"\bgithub_pat_[A-Za-z0-9_]{20,}\b"),
    re.compile(r"\bsk-[A-Za-z0-9_-]{20,}\b"),                 # chave de API tipo sk-
    re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}\b"),          # Slack
    re.compile(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}\b"),  # JWT
    re.compile(r"(?i)\b(password|passwd|senha|api[_-]?key|secret|token|"
               r"authorization)\s*[:=]\s*\S+"),
    re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._-]{16,}"),
    re.compile(r"\b\d{3}\.\d{3}\.\d{3}-\d{2}\b"),             # CPF formatado
]


def _luhn(digits):
    total, alt = 0, False
    for ch in reversed(digits):
        d = int(ch)
        if alt:
            d = d * 2 - 9 if d * 2 > 9 else d * 2
        total += d
        alt = not alt
    return total % 10 == 0


def _entropy(s):
    if not s:
        return 0.0
    counts = {}
    for ch in s:
        counts[ch] = counts.get(ch, 0) + 1
    n = len(s)
    return -sum((c / n) * math.log2(c / n) for c in counts.values())


def looks_sensitive(text):
    """True se o texto parece segredo e nao deve ir pro historico.

    Conservador de proposito: falso positivo custa uma copia fora do
    historico; falso negativo custa uma senha gravada em disco.
    """
    t = text.strip()
    if not t:
        return False
    for pat in _SECRET_PATTERNS:
        if pat.search(t):
            return True
    # Cartao: 13-19 digitos (com ou sem separador) passando no Luhn.
    for m in re.finditer(r"\b(?:\d[ -]?){12,18}\d\b", t):
        digits = re.sub(r"\D", "", m.group(0))
        if 13 <= len(digits) <= 19 and _luhn(digits):
            return True
    # Token unico sem espaco, classes misturadas e entropia alta:
    # cara de senha gerada. URL, caminho e palavra comum nao caem aqui.
    if " " not in t and "\n" not in t and 10 <= len(t) <= 128:
        if "://" not in t and not t.startswith(("/", "~", "./")):
            classes = sum(bool(re.search(p, t)) for p in
                          (r"[a-z]", r"[A-Z]", r"\d", r"[^A-Za-z0-9]"))
            if classes >= 3 and _entropy(t) >= 3.4:
                return True
            # Base64/hex longo e denso tambem e tratado como segredo.
            if len(t) >= 32 and re.fullmatch(r"[A-Za-z0-9+/=_-]+", t) \
                    and _entropy(t) >= 4.2:
                return True
    return False


def classify(text):
    t = text.strip()
    if re.match(r"https?://\S+$", t):
        return "link"
    if re.match(r"[^@\s]+@[^@\s]+\.[^@\s]+$", t):
        return "email"
    if t.startswith(("/", "~/")) and "\n" not in t:
        return "path"
    if "\n" in t and (re.search(r"[{}();=<>]", t)
                      or re.search(r"^\s{2,}\S", t, re.M)):
        return "code"
    return "text"


def image_dir():
    d = os.path.join(state_dir(), "clipboard-images")
    os.makedirs(d, mode=0o700, exist_ok=True)
    try:
        os.chmod(d, 0o700)
    except OSError:
        pass
    return d


def item_size(i):
    if i.get("kind") == "image":
        return int(i.get("bytes", 0))
    return len(i.get("text", "").encode("utf-8"))


def prune(items):
    pinned = [i for i in items if i.get("pinned")][:MAX_PINS]
    rest, total, img_total = [], 0, 0
    for i in items:
        if i.get("pinned"):
            continue
        size = item_size(i)
        if len(rest) >= MAX_ITEMS:
            continue
        if i.get("kind") == "image":
            if img_total + size > MAX_IMAGE_TOTAL_BYTES:
                continue
            img_total += size
        elif total + size > MAX_TOTAL_BYTES:
            continue
        rest.append(i)
        total += size
    keep = {i["id"] for i in pinned + rest}
    for i in items:
        if i["id"] not in keep and i.get("kind") == "image":
            try:
                os.unlink(os.path.join(image_dir(), i.get("file", "")))
            except OSError:
                pass
    return [i for i in items if i["id"] in keep]


def import_legacy_pins(data):
    if data.get("pins_imported"):
        return data
    data["pins_imported"] = True
    try:
        with open(os.path.join(state_dir(), "clipboard-pins.json"),
                  encoding="utf-8") as f:
            pins = json.load(f)
    except (OSError, ValueError):
        return data
    existing = {i.get("hash") for i in data["items"]}
    for text in pins if isinstance(pins, list) else []:
        if not isinstance(text, str) or not text.strip():
            continue
        h = hashlib.sha256(text.encode("utf-8")).hexdigest()
        if h in existing:
            continue
        data["items"].append({
            "id": uuid.uuid4().hex[:12], "text": text, "hash": h,
            "ts": int(time.time()), "pinned": True,
            "kind": classify(text),
            # Fixado antigo que parece segredo entra mascarado:
            # foi escolha explicita do usuario fixar, apagar e dele.
            "masked": looks_sensitive(text)})
    data["items"] = prune(data["items"])
    return data


def add_text(data, text, pinned=False, allow_masked=False):
    """Retorna (status, item). status: stored|duplicate|sensitive|too-big|empty"""
    raw = text.encode("utf-8")
    if not text.strip():
        return "empty", None
    if len(raw) > MAX_ITEM_BYTES:
        return "too-big", None
    sensitive = looks_sensitive(text)
    if sensitive and not allow_masked:
        return "sensitive", None
    h = hashlib.sha256(raw).hexdigest()
    for item in data["items"]:
        if item.get("hash") == h:
            item["ts"] = int(time.time())
            data["items"].remove(item)
            data["items"].insert(0, item)
            return "duplicate", item
    item = {"id": uuid.uuid4().hex[:12], "text": text, "hash": h,
            "ts": int(time.time()), "pinned": pinned,
            "kind": classify(text), "masked": sensitive}
    data["items"].insert(0, item)
    data["items"] = prune(data["items"])
    return "stored", item


def add_image(data, raw):
    """Imagem copiada: PNG validado por magic, teto por item e total.

    Privacidade: imagem nao tem filtro de segredo possivel, entao o
    card da UI avisa que captura de tela com senha entra se copiada.
    Arquivo 0600 em diretorio 0700, igual ao estado.
    """
    if not raw.startswith(PNG_MAGIC):
        return "not-png", None
    if len(raw) > MAX_IMAGE_BYTES:
        return "too-big", None
    h = hashlib.sha256(raw).hexdigest()
    for item in data["items"]:
        if item.get("hash") == h:
            item["ts"] = int(time.time())
            data["items"].remove(item)
            data["items"].insert(0, item)
            return "duplicate", item
    name = h[:24] + ".png"
    path = os.path.join(image_dir(), name)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(raw)
    os.chmod(path, 0o600)
    item = {"id": uuid.uuid4().hex[:12], "text": "", "hash": h,
            "ts": int(time.time()), "pinned": False, "kind": "image",
            "masked": False, "file": name, "bytes": len(raw)}
    data["items"].insert(0, item)
    data["items"] = prune(data["items"])
    return "stored", item


def public_item(item):
    if item.get("kind") == "image":
        return {
            "id": item["id"], "preview": "Imagem copiada",
            "kind": "image", "pinned": bool(item.get("pinned")),
            "masked": False, "ts": item.get("ts", 0),
            "bytes": int(item.get("bytes", 0)), "lines": 0,
            "thumb": os.path.join(image_dir(), item.get("file", "")),
        }
    text = item.get("text", "")
    first = next((l.strip() for l in text.splitlines() if l.strip()), "")
    return {
        "id": item["id"],
        "preview": "••••••••" if item.get("masked") else first[:PREVIEW_CHARS],
        "kind": item.get("kind", "text"),
        "pinned": bool(item.get("pinned")),
        "masked": bool(item.get("masked")),
        "ts": item.get("ts", 0),
        "bytes": len(text.encode("utf-8")),
        "lines": text.count("\n") + 1 if text else 0,
    }


def cmd_store():
    raw = sys.stdin.buffer.read(MAX_ITEM_BYTES + 1)
    if len(raw) > MAX_ITEM_BYTES:
        emit({"status": "too-big"})
        return 0
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        emit({"status": "not-text"})
        return 0
    data = import_legacy_pins(load())
    status, _ = add_text(data, text)
    if status in ("stored", "duplicate"):
        save(data)
    elif status == "sensitive":
        # Carimbo de recusa pro som de negar da shell: so a hora,
        # nunca o conteudo recusado.
        try:
            with open(os.path.join(state_dir(), "clipboard-denied"),
                      "w", encoding="utf-8") as f:
                f.write(str(int(time.time())))
        except OSError:
            pass
    emit({"status": status})
    return 0


def cmd_list():
    data = import_legacy_pins(load())
    save(data)  # persiste a importacao unica dos pins antigos
    items = sorted(data["items"],
                   key=lambda i: (not i.get("pinned"), -i.get("ts", 0)))
    emit({"items": [public_item(i) for i in items],
          "limits": {"maxItems": MAX_ITEMS, "maxPins": MAX_PINS,
                     "maxItemBytes": MAX_ITEM_BYTES,
                     "maxImageBytes": MAX_IMAGE_BYTES}})


def find(data, item_id):
    for item in data["items"]:
        if item["id"] == item_id:
            return item
    return None


def cmd_copy(item_id):
    item = find(load(), item_id)
    if item is None:
        emit({"ok": False, "error": "not-found"})
        return 1
    try:
        if item.get("kind") == "image":
            with open(os.path.join(image_dir(), item["file"]), "rb") as f:
                raw = f.read()
            subprocess.run(["wl-copy", "--type", "image/png"], input=raw,
                           check=True, timeout=10)
        else:
            # stdin, nunca argv: o texto nao aparece no ps.
            subprocess.run(["wl-copy"],
                           input=item["text"].encode("utf-8"),
                           check=True, timeout=10)
    except (OSError, subprocess.SubprocessError) as e:
        emit({"ok": False, "error": str(e)[:200]})
        return 1
    emit({"ok": True})
    return 0


def cmd_copy_latest():
    items = [i for i in load()["items"] if not i.get("pinned")]
    if not items:
        emit({"ok": False, "error": "empty"})
        return 1
    latest = max(items, key=lambda i: i.get("ts", 0))
    return cmd_copy(latest["id"])


def _unlink_image(item):
    if item.get("kind") == "image":
        try:
            os.unlink(os.path.join(image_dir(), item.get("file", "")))
        except OSError:
            pass


def cmd_delete(item_id):
    data = load()
    before = len(data["items"])
    for i in data["items"]:
        if i["id"] == item_id:
            _unlink_image(i)
    data["items"] = [i for i in data["items"] if i["id"] != item_id]
    save(data)
    emit({"ok": len(data["items"]) < before})
    return 0


def cmd_clear():
    data = load()
    for i in data["items"]:
        if not i.get("pinned"):
            _unlink_image(i)
    data["items"] = [i for i in data["items"] if i.get("pinned")]
    save(data)
    emit({"ok": True, "kept": len(data["items"])})
    return 0


def cmd_pin(item_id):
    data = load()
    item = find(data, item_id)
    if item is None:
        emit({"ok": False, "error": "not-found"})
        return 1
    if not item.get("pinned") and \
            sum(1 for i in data["items"] if i.get("pinned")) >= MAX_PINS:
        emit({"ok": False, "error": "pin-limit"})
        return 1
    item["pinned"] = not item.get("pinned")
    data["items"] = prune(data["items"])
    save(data)
    emit({"ok": True, "pinned": bool(item["pinned"])})
    return 0


def cmd_ensure_watcher():
    # Um watcher so: se ja existe wl-paste vigiando este script, nao
    # sobe outro (watcher duplicado grava a mesma copia duas vezes e
    # o dedupe esconde o sintoma, mas o processo fica vazando).
    try:
        out = subprocess.run(["pgrep", "-af", "wl-paste"],
                             capture_output=True, text=True, timeout=10)
        if "clipboard.py" in out.stdout and "store" in out.stdout:
            emit({"ok": True, "watcher": "already-running"})
            return 0
    except (OSError, subprocess.SubprocessError):
        pass
    script = os.path.abspath(__file__)
    try:
        subprocess.Popen(
            ["wl-paste", "--type", "text", "--watch",
             sys.executable, script, "store"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            start_new_session=True)
        subprocess.Popen(
            ["wl-paste", "--type", "image/png", "--watch",
             sys.executable, script, "store-image"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            start_new_session=True)
    except OSError as e:
        emit({"ok": False, "error": str(e)[:200]})
        return 1
    emit({"ok": True, "watcher": "started"})
    return 0


def cmd_store_image():
    raw = sys.stdin.buffer.read(MAX_IMAGE_BYTES + 1)
    if len(raw) > MAX_IMAGE_BYTES:
        emit({"status": "too-big"})
        return 0
    data = import_legacy_pins(load())
    status, _ = add_image(data, raw)
    if status in ("stored", "duplicate"):
        save(data)
    emit({"status": status})
    return 0


def cmd_import_cliphist():
    try:
        out = subprocess.run(["cliphist", "list"], capture_output=True,
                             text=True, timeout=15)
    except (OSError, subprocess.SubprocessError) as e:
        emit({"ok": False, "error": str(e)[:200]})
        return 1
    data = import_legacy_pins(load())
    imported = skipped = 0
    # cliphist lista do mais novo pro mais velho; importa ao contrario
    # pra ordem final ficar cronologica.
    for line in reversed(out.stdout.splitlines()):
        if "\t" not in line:
            continue
        try:
            dec = subprocess.run(["cliphist", "decode"], input=line,
                                 capture_output=True, text=True, timeout=10)
        except (OSError, subprocess.SubprocessError):
            skipped += 1
            continue
        status, _ = add_text(data, dec.stdout)
        if status == "stored":
            imported += 1
        else:
            skipped += 1
    save(data)
    emit({"ok": True, "imported": imported, "skipped": skipped})
    return 0


def main(argv):
    if len(argv) < 2:
        emit({"error": "usage"})
        return 2
    cmd, args = argv[1], argv[2:]
    if cmd == "store":
        return cmd_store()
    if cmd == "store-image":
        return cmd_store_image()
    if cmd == "list":
        cmd_list()
        return 0
    if cmd == "copy-latest":
        return cmd_copy_latest()
    if cmd == "copy" and args:
        return cmd_copy(args[0])
    if cmd == "delete" and args:
        return cmd_delete(args[0])
    if cmd == "clear":
        return cmd_clear()
    if cmd == "pin" and args:
        return cmd_pin(args[0])
    if cmd == "ensure-watcher":
        return cmd_ensure_watcher()
    if cmd == "import-cliphist":
        return cmd_import_cliphist()
    emit({"error": "unknown"})
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
