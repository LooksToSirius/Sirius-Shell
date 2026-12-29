#!/usr/bin/env python3
"""Lista wallpapers e prepara thumbnails em cache, sob demanda.

Uso:
  wallpapers.py list <pasta>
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


def list_items(folder):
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
    return items, ""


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
    if len(argv) < 3 or argv[1] not in ("list", "prepare"):
        print(json.dumps({"items": [], "error": "uso: list|prepare <pasta>"}))
        return 2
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


if __name__ == "__main__":
    sys.exit(main(sys.argv))
