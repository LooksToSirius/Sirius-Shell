#!/usr/bin/env python3
"""Lista wallpapers e prepara thumbnails em cache, sob demanda.

Uso:
  wallpapers.py list <pasta>
  wallpapers.py list --bundled   (so os que vem com a Sirius;
                                  boas-vindas de quem ainda nao
                                  tem pasta de wallpapers)
  wallpapers.py prepare <pasta> <indice-central> <raio>

Saida: uma linha JSON {"items": [...], "error": ""}.
Cada item: path, name, folder (relativa), thumb, thumbReady.

A lista e recursiva e nao decodifica imagem nenhuma. `prepare`
gera thumbnail 640x360 (crop central, jpeg) so da janela pedida
ao redor do indice central, em ~/.cache/sirius-shell/
wallpaper-thumbs/, nomeada por hash de caminho+mtime+tamanho —
trocar o arquivo invalida o cache sozinho. Sem ffmpeg, thumbReady
fica false e a UI cai pro original com decode limitado no QML.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys

EXTS = {".png", ".jpg", ".jpeg", ".webp"}
CACHE = os.path.join(
    os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
    "sirius-shell", "wallpaper-thumbs")


def thumb_path(path):
    try:
        st = os.stat(path)
        key = "%s|%d|%d" % (os.path.abspath(path), st.st_mtime_ns, st.st_size)
    except OSError:
        key = os.path.abspath(path)
    digest = hashlib.sha1(key.encode("utf-8")).hexdigest()
    return os.path.join(CACHE, digest + ".jpg")


def list_items(folder, _bundled=False):
    folder = os.path.expanduser(folder or "")
    items = []
    if not os.path.isdir(folder):
        return items, "pasta inexistente"
    for root, dirs, files in os.walk(folder):
        dirs.sort(key=str.lower)
        for name in sorted(files, key=str.lower):
            if os.path.splitext(name)[1].lower() not in EXTS:
                continue
            path = os.path.join(root, name)
            rel_dir = os.path.relpath(root, folder)
            thumb = thumb_path(path)
            items.append({
                "path": path,
                "name": name,
                "folder": "" if rel_dir == "." else rel_dir,
                "thumb": thumb,
                "thumbReady": os.path.isfile(thumb),
            })
    items.sort(key=lambda it: (it["folder"].lower(), it["name"].lower()))
    if _bundled:
        return items, ""
    return bundled_items() + items, ""


def bundled_items():
    """Wallpapers que vem com a Sirius (e pacote opcional da Moon).

    Animados por shader primeiro: o .jpg e o quadro estatico
    (matugen e fallback); o id do shader vai junto para o seletor
    ligar a camada animada. Pasta "Sirius animado" no seletor.
    """
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    extra_all = []
    for sub, label in (("wallpapers", "Sirius"),
                       ("wallpapers-moon", "Moon")):
        bundled = os.path.join(here, "assets", sub)
        if os.path.isdir(bundled):
            extra, _ = list_items(bundled, _bundled=True)
            for it in extra:
                it["folder"] = label
            # Prepende como a lista antiga fazia: pacote da Moon
            # antes dos da Sirius, ordem do seletor intacta.
            extra_all = extra + extra_all
    animated = []
    shader_dir = os.path.join(here, "assets", "wallpapers-shader")
    if os.path.isdir(shader_dir):
        extra, _ = list_items(shader_dir, _bundled=True)
        for it in extra:
            if it["folder"] or not it["name"].startswith("sirius-shader-"):
                continue
            it["folder"] = "Sirius animado"
            it["shader"] = it["name"][len("sirius-shader-"):]
            it["shader"] = os.path.splitext(it["shader"])[0]
            animated.append(it)
    return animated + extra_all


def make_thumb(path, thumb, run=subprocess.run):
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return False
    os.makedirs(os.path.dirname(thumb), exist_ok=True)
    tmp = thumb + ".tmp.jpg"
    vf = ("scale=640:360:force_original_aspect_ratio=increase,"
          "crop=640:360")
    try:
        out = run([ffmpeg, "-v", "error", "-y", "-i", path,
                   "-vf", vf, "-frames:v", "1", "-q:v", "4", tmp],
                  capture_output=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return False
    if out.returncode != 0 or not os.path.isfile(tmp):
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return False
    os.replace(tmp, thumb)
    return True


def prepare(items, center, radius, maker=make_thumb):
    if not items:
        return 0
    center = max(0, min(center, len(items) - 1))
    radius = max(0, radius)
    made = 0
    for i in range(max(0, center - radius),
                   min(len(items), center + radius + 1)):
        it = items[i]
        if it["thumbReady"]:
            continue
        if maker(it["path"], it["thumb"]):
            it["thumbReady"] = True
            made += 1
    return made


def main(argv):
    if len(argv) >= 2 and argv[1] == "online":
        items, error = online_search(" ".join(argv[2:]))
        print(json.dumps({"items": items, "error": error},
                         ensure_ascii=False))
        return 0
    if len(argv) >= 4 and argv[1] == "download":
        path, error = online_download(argv[2], argv[3],
                                      argv[4] if len(argv) > 4 else "")
        print(json.dumps({"path": path, "error": error},
                         ensure_ascii=False))
        return 0 if path else 1
    if len(argv) < 3 or argv[1] not in ("list", "prepare"):
        print(json.dumps({"items": [], "error": "uso: list|prepare <pasta>"}))
        return 2
    if argv[1] == "list" and argv[2] == "--bundled":
        print(json.dumps({"items": bundled_items(), "error": ""},
                         ensure_ascii=False))
        return 0
    items, error = list_items(argv[2])
    if argv[1] == "prepare" and not error:
        try:
            center = int(argv[3]) if len(argv) > 3 else 0
            radius = int(argv[4]) if len(argv) > 4 else 8
        except ValueError:
            center, radius = 0, 8
        prepare(items, center, radius)
    print(json.dumps({"items": items, "error": error}, ensure_ascii=False))
    return 0




# ---------- online: Openverse, so CC0 e dominio publico ----------
# Sem chave de API e sem rastreamento: a busca manda so o termo.
# Licenca filtrada na fonte (cc0,pdm) e conferida de novo aqui;
# resultado fora disso e descartado. Anonimo tem teto diario de
# busca na fonte, entao resultado fica em cache por termo.
import re
import time
import urllib.parse
import urllib.request

OPENVERSE = "https://api.openverse.org/v1/images/"
ALLOWED_LICENSES = {"cc0", "pdm"}
MAX_DOWNLOAD_BYTES = 25 * 1024 * 1024
ONLINE_CACHE = os.path.join(
    os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
    "sirius-shell", "wallpaper-online")


def _fetch_json(url, opener=None, timeout=15):
    req = urllib.request.Request(url, headers={
        "User-Agent": "SiriusShell/1.0 (wallpaper picker)"})
    with (opener or urllib.request.urlopen)(req, timeout=timeout) as r:
        return json.load(r)


def parse_openverse(data):
    items = []
    for r in data.get("results", []):
        lic = (r.get("license") or "").lower()
        url = r.get("url") or ""
        if lic not in ALLOWED_LICENSES or not url.startswith("https://"):
            continue
        w, h = r.get("width") or 0, r.get("height") or 0
        if w and h and w < h:
            continue  # wallpaper e paisagem
        title = (r.get("title") or "wallpaper").strip()
        items.append({
            "path": "", "name": title[:80], "folder": "Openverse",
            "thumb": r.get("thumbnail") or url, "thumbReady": True,
            "online": True, "url": url, "license": lic.upper(),
            "creator": r.get("creator") or "",
            "source": r.get("foreign_landing_url") or "",
            "width": w, "height": h,
        })
    return items


def online_search(query, opener=None):
    query = (query or "landscape").strip()[:80] or "landscape"
    os.makedirs(ONLINE_CACHE, exist_ok=True)
    key = hashlib.sha1(query.lower().encode()).hexdigest()
    cache = os.path.join(ONLINE_CACHE, key + ".json")
    try:
        if time.time() - os.path.getmtime(cache) < 86400:
            with open(cache, encoding="utf-8") as f:
                return json.load(f), ""
    except (OSError, ValueError):
        pass
    params = urllib.parse.urlencode({
        "q": query, "license": "cc0,pdm", "aspect_ratio": "wide",
        "size": "large", "page_size": 20, "mature": "false"})
    try:
        data = _fetch_json(OPENVERSE + "?" + params, opener=opener)
    except Exception as e:
        return [], "rede: %s" % str(e)[:120]
    items = parse_openverse(data)
    try:
        with open(cache, "w", encoding="utf-8") as f:
            json.dump(items, f, ensure_ascii=False)
    except OSError:
        pass
    return items, ""


def online_download(url, folder, name="wallpaper", opener=None):
    if not url.startswith("https://"):
        return "", "url recusada"
    folder = os.path.expanduser(folder or "")
    os.makedirs(folder, exist_ok=True)
    ext = os.path.splitext(urllib.parse.urlparse(url).path)[1].lower()
    if ext not in EXTS:
        ext = ".jpg"
    safe = re.sub(r"[^A-Za-z0-9._-]+", "-", name).strip("-")[:60] \
        or "wallpaper"
    dest = os.path.join(folder, safe + ext)
    n = 2
    while os.path.exists(dest):
        dest = os.path.join(folder, "%s-%d%s" % (safe, n, ext))
        n += 1
    req = urllib.request.Request(url, headers={
        "User-Agent": "SiriusShell/1.0 (wallpaper picker)"})
    try:
        with (opener or urllib.request.urlopen)(req, timeout=30) as r:
            raw = r.read(MAX_DOWNLOAD_BYTES + 1)
    except Exception as e:
        return "", "rede: %s" % str(e)[:120]
    if len(raw) > MAX_DOWNLOAD_BYTES:
        return "", "arquivo grande demais"
    if not (raw.startswith(b"\xff\xd8") or raw.startswith(b"\x89PNG")
            or raw[:4] == b"RIFF"):
        return "", "nao parece imagem"
    tmp = dest + ".tmp"
    with open(tmp, "wb") as f:
        f.write(raw)
    os.replace(tmp, dest)
    return dest, ""

if __name__ == "__main__":
    sys.exit(main(sys.argv))
