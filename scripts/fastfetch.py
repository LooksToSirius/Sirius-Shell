#!/usr/bin/env python3
"""Artes ASCII do fastfetch na Sirius: repositorio embutido, upload
proprio, sincronizacao e aplicacao com as cores da paleta.

Uso:
  fastfetch.py catalog            -> JSON {installed, current, arts...}
  fastfetch.py preview ID         -> JSON {id, text, image, w, h}
  fastfetch.py previews ID,ID...  -> JSON {previews: {id: text}}
  fastfetch.py apply ID COR       -> grava o logo no config.jsonc
                                     COR: paleta | distro | mono
  fastfetch.py apply-random COR   -> logo aleatorio a cada terminal
                                     (glob do fastfetch)
  fastfetch.py apply-current      -> reaplica o que esta no
                                     settings.json (troca de paleta)
  fastfetch.py upload CAMINHO     -> copia arte propria (.txt/.ansi/
                                     imagem) pra pasta do usuario
  fastfetch.py remove ID          -> remove arte propria (user:*)
  fastfetch.py sync               -> baixa os logos oficiais do
                                     fastfetch-cli/fastfetch (MIT)

As artes embutidas vivem em assets/fastfetch-art/distro e vieram
prontas do repositorio oficial do fastfetch (MIT, ver CREDITS.md
la dentro); a Sirius nao desenha arte nenhuma. O config.jsonc do
usuario e mesclado, nunca substituido: o original fica guardado em
config.jsonc.sirius-original na primeira aplicacao.
"""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config/settings.json")
BUNDLED = os.path.join(SHELL_DIR, "assets/fastfetch-art/distro")
FF_DIR = os.environ.get("SIRIUS_FASTFETCH_DIR") or os.path.join(
    os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
    "fastfetch")
DATA_DIR = os.environ.get("SIRIUS_FASTFETCH_DATA") or os.path.join(
    os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share"),
    "sirius-shell/fastfetch-art")
USER_DIR = os.path.join(DATA_DIR, "user")
SYNC_DIR = os.path.join(DATA_DIR, "synced")
RANDOM_DIR = os.path.join(FF_DIR, "sirius-art-random")
CONFIG = os.path.join(FF_DIR, "config.jsonc")
UA = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) SiriusShell/1.0"}
REPO = "https://github.com/fastfetch-cli/fastfetch"
IMAGE_EXTS = (".png", ".jpg", ".jpeg", ".webp", ".svg")
TEXT_EXTS = (".txt", ".ansi")
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
PLACEHOLDER_RE = re.compile(r"\$[1-9]")

# Nomes que o title-case simples estraga.
NAMES = {
    "arch": "Arch Linux", "nixos": "NixOS", "macos": "macOS",
    "opensuse": "openSUSE", "pop": "Pop!_OS", "linuxmint": "Linux Mint",
    "endeavouros": "EndeavourOS", "cachyos": "CachyOS",
    "garuda": "Garuda Linux", "manjaro": "Manjaro", "fedora": "Fedora",
    "debian": "Debian", "ubuntu": "Ubuntu", "gentoo": "Gentoo",
    "void": "Void Linux", "alpine": "Alpine Linux", "kali": "Kali Linux",
    "mx": "MX Linux", "rhel": "RHEL", "freebsd": "FreeBSD",
    "openbsd": "OpenBSD", "netbsd": "NetBSD", "dragonfly": "DragonFly BSD",
    "ghostbsd": "GhostBSD", "windows": "Windows", "linux": "Linux (Tux)",
    "fastfetch": "Fastfetch", "unknown": "Desconhecido",
    "garuda_dragon": "Garuda Dragon", "berserkarch": "Berserk Arch",
    "lainos": "LainOS", "blackmesa": "Black Mesa", "aperture": "Aperture",
    "amogos": "AmogOS", "origami": "Origami", "bonsai": "Bonsai",
    "tuxedo_os": "Tuxedo OS", "steamdeck": "Steam Deck",
    "steamos": "SteamOS", "chromeos": "ChromeOS", "android": "Android",
}


def pretty(stem):
    if stem in NAMES:
        return NAMES[stem]
    small = stem.endswith("_small")
    base = stem[:-6] if small else stem
    if base in NAMES:
        name = NAMES[base]
    else:
        name = " ".join(w.capitalize() for w in base.split("_") if w)
    return name + (" (pequena)" if small else "")


def cfg():
    try:
        with open(SETTINGS) as fh:
            return json.load(fh)
    except Exception:
        return {}


def art_files(directory):
    try:
        names = sorted(os.listdir(directory))
    except OSError:
        return []
    return [os.path.join(directory, n) for n in names
            if os.path.isfile(os.path.join(directory, n))]


def measure(path):
    """(largura, altura, cores) de uma arte de texto; imagem = 0,0,0."""
    if not path.lower().endswith(TEXT_EXTS):
        return 0, 0, 0
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError:
        return 0, 0, 0
    lines = ANSI_RE.sub("", text).splitlines()
    width = max((len(PLACEHOLDER_RE.sub("", l)) for l in lines),
                default=0)
    colors = len(set(PLACEHOLDER_RE.findall(text)))
    return width, len(lines), colors


def entry(art_id, name, cat, path, source, builtin=""):
    w, h, colors = measure(path) if path else (0, 0, 0)
    return {"id": art_id, "name": name, "cat": cat, "w": w, "h": h,
            "colors": colors, "source": source, "builtin": builtin,
            "image": path if path.lower().endswith(IMAGE_EXTS) else ""}


def indexed(directory, index_path, source):
    """Artes de um diretorio grande pelo indice gravado: ler 537
    arquivos a cada abertura das Configuracoes custava ~0,45s na
    maquina do autor. Sem indice, varre (e o sync grava o dele)."""
    try:
        with open(index_path) as fh:
            rows = json.load(fh)["arts"]
        return {r["id"]: {"id": r["id"], "name": r["name"],
                           "cat": r["cat"], "w": r["w"], "h": r["h"],
                           "colors": r["colors"], "source": source,
                           "builtin": r["builtin"], "image": ""}
                for r in rows}
    except Exception:
        pass
    arts = {}
    for path in art_files(directory):
        if not path.lower().endswith(TEXT_EXTS):
            continue
        stem = os.path.splitext(os.path.basename(path))[0]
        cat = "pequena" if stem.endswith("_small") else "distro"
        arts["distro:" + stem] = entry(
            "distro:" + stem, pretty(stem), cat, path, source, stem)
    return arts


def write_index(directory, index_path):
    rows = []
    for path in art_files(directory):
        if not path.lower().endswith(TEXT_EXTS):
            continue
        stem = os.path.splitext(os.path.basename(path))[0]
        w, h, colors = measure(path)
        rows.append({"id": "distro:" + stem, "name": pretty(stem),
                     "cat": "pequena" if stem.endswith("_small")
                     else "distro",
                     "w": w, "h": h, "colors": colors,
                     "builtin": stem})
    with open(index_path, "w") as fh:
        json.dump({"count": len(rows), "arts": rows}, fh,
                  ensure_ascii=False)
    return len(rows)


def collect():
    """Todas as artes: embutidas, sincronizadas e do usuario.
    Sincronizada com o mesmo id da embutida vence (e mais nova)."""
    arts = indexed(BUNDLED, os.path.join(
        os.path.dirname(BUNDLED), "index.json"), "bundled")
    arts.update(indexed(SYNC_DIR, os.path.join(
        DATA_DIR, "synced-index.json"), "synced"))
    for path in art_files(USER_DIR):
        if not path.lower().endswith(TEXT_EXTS + IMAGE_EXTS):
            continue
        stem = os.path.splitext(os.path.basename(path))[0]
        arts["user:" + stem] = entry(
            "user:" + stem, pretty(stem), "minha", path, "user")
    return arts


def find(art_id):
    """Uma arte sem varrer o repositorio inteiro."""
    if art_id.startswith("distro:"):
        stem = art_id.split(":", 1)[1]
        if not re.fullmatch(r"[a-z0-9_-]+", stem):
            return None
        for directory, source in ((SYNC_DIR, "synced"),
                                  (BUNDLED, "bundled")):
            path = os.path.join(directory, stem + ".txt")
            if os.path.isfile(path):
                cat = "pequena" if stem.endswith("_small") else "distro"
                return entry(art_id, pretty(stem), cat, path, source,
                             stem)
        return None
    if art_id.startswith("user:"):
        stem = art_id.split(":", 1)[1]
        for path in art_files(USER_DIR):
            if os.path.splitext(os.path.basename(path))[0] == stem:
                return entry(art_id, pretty(stem), "minha", path,
                             "user")
    return None


def path_of(art):
    if art["source"] == "bundled":
        return os.path.join(BUNDLED, art["builtin"] + ".txt")
    if art["source"] == "synced":
        return os.path.join(SYNC_DIR, art["builtin"] + ".txt")
    for path in art_files(USER_DIR):
        if os.path.splitext(os.path.basename(path))[0] == \
                art["id"].split(":", 1)[1]:
            return path
    return ""


def strip_jsonc(text):
    """JSONC -> JSON: tira comentarios e virgula final sem tocar
    em string."""
    out, i, in_str = [], 0, False
    while i < len(text):
        ch = text[i]
        if in_str:
            out.append(ch)
            if ch == "\\" and i + 1 < len(text):
                out.append(text[i + 1]); i += 2; continue
            if ch == '"':
                in_str = False
            i += 1; continue
        if ch == '"':
            in_str = True; out.append(ch); i += 1; continue
        if text.startswith("//", i):
            j = text.find("\n", i)
            i = len(text) if j < 0 else j
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            i = len(text) if j < 0 else j + 2
            continue
        out.append(ch); i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))


def read_config():
    try:
        with open(CONFIG, encoding="utf-8") as fh:
            text = fh.read()
    except OSError:
        return {}, None
    try:
        data = json.loads(strip_jsonc(text))
        return (data if isinstance(data, dict) else {}), None
    except Exception as e:
        return None, str(e)[:160]


def palette_colors(c, mode, pal=None):
    """Mapa $1..$9 do logo: paleta da Sirius, mono, ou None
    (cores originais da distro/arte)."""
    if mode == "distro":
        return None
    try:
        spec = importlib.util.spec_from_file_location(
            "sirius_system", os.path.join(SHELL_DIR, "scripts/system.py"))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        pal = pal or mod._palette(c)
        kitty = mod.kitty_colors(c, pal)
        seq = [pal["primary"], pal["secondary"], pal["tertiary"],
               kitty["color5"], kitty["color6"], kitty["color2"],
               kitty["color3"], kitty["color4"], kitty["color1"]]
    except Exception:
        seq = ["#ffb4aa", "#dbc58c", "#c6a0f6", "#f5c2e7", "#8bd5ca",
               "#a6da95", "#f0d48a", "#8aadf4", "#f38ba8"]
    if mode == "mono":
        seq = [seq[0]] * 9
    return {str(i): col.lower() for i, col in enumerate(seq, 1)}, seq[0]


def write_config(logo, keys_color):
    data, err = read_config()
    if data is None:
        return {"ok": False,
                "error": "config.jsonc ilegivel, nao mexi: " + err}
    os.makedirs(FF_DIR, exist_ok=True)
    original = CONFIG + ".sirius-original"
    if os.path.exists(CONFIG) and not os.path.exists(original):
        shutil.copy2(CONFIG, original)
    if "$schema" not in data:
        data = {"$schema": "https://github.com/fastfetch-cli/fastfetch"
                "/raw/dev/doc/json_schema.json", **data}
    old_logo = data.get("logo") if isinstance(data.get("logo"), dict) \
        else {}
    merged = dict(old_logo)
    for key in ("type", "source", "color"):
        merged.pop(key, None)
    merged.update(logo)
    data["logo"] = merged
    if keys_color:
        display = data.get("display") \
            if isinstance(data.get("display"), dict) else {}
        color = display.get("color") \
            if isinstance(display.get("color"), dict) else {}
        color["keys"] = keys_color
        # O titulo (usuario@host) tem cor propria no fastfetch e
        # ficava no ciano ANSI padrao mesmo com logo e chaves na
        # paleta: acompanha a mesma cor.
        color["title"] = keys_color
        display["color"] = color
        data["display"] = display
    if "modules" not in data:
        data["modules"] = ["title", "separator", "os", "host", "kernel",
                           "uptime", "packages", "shell", "wm",
                           "terminal", "cpu", "gpu", "memory", "disk",
                           "break", "colors"]
    text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    try:
        with open(CONFIG, encoding="utf-8") as fh:
            if fh.read() == text:
                return {"ok": True, "config": CONFIG, "skipped": True}
    except Exception:
        pass
    tmp = CONFIG + ".sirius-tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.replace(tmp, CONFIG)
    return {"ok": True, "config": CONFIG}


def apply_art(art_id, mode, c=None, pal=None):
    if mode not in ("paleta", "distro", "mono"):
        mode = "paleta"
    colors = palette_colors(c if c is not None else cfg(), mode, pal)
    color_map, keys = colors if colors else (None, "")
    if art_id == "builtin:auto":
        logo = {"type": "builtin"}
        if color_map:
            logo["color"] = color_map
        return {**write_config(logo, keys), "id": art_id}
    if art_id == "none":
        return {**write_config({"type": "none"}, ""), "id": art_id}
    art = find(art_id)
    if not art:
        return {"ok": False, "error": "arte desconhecida: " + art_id}
    path = path_of(art)
    if art["builtin"] and mode == "distro":
        # Cores nativas: quem sabe a cor de cada distro e o
        # proprio fastfetch, pelo logo builtin.
        logo = {"type": "builtin", "source": art["builtin"]}
        return {**write_config(logo, ""), "id": art_id}
    if art["image"]:
        logo = {"type": "auto", "source": path}
        return {**write_config(logo, keys), "id": art_id}
    logo = {"type": "file", "source": path}
    if color_map:
        logo["color"] = color_map
    return {**write_config(logo, keys), "id": art_id}


def refresh_random_dir():
    """Pasta de links com todas as artes de texto: o glob do
    fastfetch sorteia uma a cada abertura do terminal."""
    os.makedirs(RANDOM_DIR, exist_ok=True)
    wanted = {}
    for art in collect().values():
        path = path_of(art)
        if path and path.lower().endswith(TEXT_EXTS):
            wanted[os.path.basename(path)] = path
    for name in os.listdir(RANDOM_DIR):
        if name not in wanted:
            try:
                os.remove(os.path.join(RANDOM_DIR, name))
            except OSError:
                pass
    for name, path in wanted.items():
        dest = os.path.join(RANDOM_DIR, name)
        try:
            if os.path.islink(dest) and os.readlink(dest) == path:
                continue
            if os.path.lexists(dest):
                os.remove(dest)
            os.symlink(path, dest)
        except OSError:
            shutil.copy2(path, dest)
    return len(wanted)


def apply_random(mode, c=None, pal=None):
    if mode not in ("paleta", "distro", "mono"):
        mode = "paleta"
    count = refresh_random_dir()
    colors = palette_colors(c if c is not None else cfg(), mode, pal)
    color_map, keys = colors if colors else (None, "")
    logo = {"type": "file",
            "source": os.path.join(RANDOM_DIR, "*.txt")}
    if color_map:
        logo["color"] = color_map
    return {**write_config(logo, keys), "id": "random", "count": count}


def apply_current(c=None, pal=None):
    """Reaplica as cores da paleta no estado atual.

    Quem escolheu arte na galeria reaplica a arte; quem nunca
    escolheu, mas usa o tema Sirius no terminal (cores seguindo a
    paleta), tem o logo que ja existe no config.jsonc recolorido:
    sem isso o fastfetch antigo ficava com a cor nativa da distro
    (o ciano do Arch) e as chaves no magenta generico pra sempre,
    porque a sincronizacao de paleta pulava quem nao tinha arte.
    O desenho nao muda, so as cores $1..$9 e as chaves. Sem config
    do fastfetch ou sem tema Sirius no terminal, nao mexe em nada.
    """
    c = cfg() if c is None else c
    mode = c.get("sysFastfetchColor", "paleta")
    if c.get("sysFastfetchRandom"):
        return apply_random(mode, c, pal)
    if c.get("sysFastfetchArt"):
        return apply_art(c["sysFastfetchArt"], mode, c, pal)
    if c.get("sysTermTheme") != "sirius" or mode == "distro" \
            or not os.path.exists(CONFIG):
        return {"ok": True, "id": "", "skipped": True}
    data, err = read_config()
    if data is None:
        return {"ok": False,
                "error": "config.jsonc ilegivel, nao mexi: " + err}
    logo = data.get("logo") if isinstance(data.get("logo"), dict) else {}
    colors = palette_colors(c, mode, pal)
    color_map, keys = colors if colors else (None, "")
    merged = {k: v for k, v in logo.items() if k != "color"}
    if not merged:
        merged = {"type": "builtin"}
    if color_map and merged.get("type") != "none":
        merged["color"] = color_map
    return {**write_config(merged, keys), "id": "current"}


def current_logo():
    data, _err = read_config()
    if not data:
        return {"type": "", "source": ""}
    logo = data.get("logo") if isinstance(data.get("logo"), dict) else {}
    return {"type": str(logo.get("type", "")),
            "source": str(logo.get("source", ""))}


def sync_meta():
    try:
        with open(os.path.join(DATA_DIR, "synced.json")) as fh:
            return json.load(fh)
    except Exception:
        return None


def cmd_catalog():
    arts = collect()
    ordered = sorted(arts.values(),
                     key=lambda a: (a["cat"] == "pequena", a["name"]))
    version = ""
    exe = shutil.which("fastfetch")
    if exe:
        try:
            version = subprocess.run(
                [exe, "--version"], capture_output=True, text=True,
                timeout=10).stdout.strip().splitlines()[0]
        except Exception:
            version = ""
    print(json.dumps({
        "installed": bool(exe), "version": version,
        "current": current_logo(), "count": len(ordered),
        "bundled": len(art_files(BUNDLED)),
        "synced": sync_meta(),
        "arts": [{k: a[k] for k in
                  ("id", "name", "cat", "w", "h", "colors", "source",
                   "image")} for a in ordered]},
        ensure_ascii=False))


def preview_text(art):
    path = path_of(art)
    if not path or art["image"]:
        return ""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError:
        return ""
    text = ANSI_RE.sub("", text)
    return PLACEHOLDER_RE.sub("", text).rstrip("\n")


def cmd_preview(art_id):
    if art_id in ("builtin:auto", "none"):
        print(json.dumps({"id": art_id, "text": "", "image": "",
                          "w": 0, "h": 0}, ensure_ascii=False))
        return
    art = find(art_id)
    if not art:
        print(json.dumps({"ok": False, "error": "arte desconhecida"}))
        return
    print(json.dumps({"id": art_id, "text": preview_text(art),
                      "image": art["image"], "w": art["w"],
                      "h": art["h"]}, ensure_ascii=False))


def cmd_previews(ids):
    out = {}
    for art_id in ids:
        art = find(art_id)
        if art:
            out[art_id] = preview_text(art)
    print(json.dumps({"previews": out}, ensure_ascii=False))


def cmd_upload(src):
    src = os.path.expanduser(src or "")
    ext = os.path.splitext(src)[1].lower()
    if ext not in TEXT_EXTS + IMAGE_EXTS:
        print(json.dumps({"ok": False,
                          "error": "formato nao suportado: " + ext}))
        return
    try:
        size = os.path.getsize(src)
    except OSError as e:
        print(json.dumps({"ok": False, "error": str(e)[:160]}))
        return
    limit = 256 * 1024 if ext in TEXT_EXTS else 4 * 1024 * 1024
    if size == 0 or size > limit:
        print(json.dumps({"ok": False,
                          "error": "arquivo vazio ou grande demais"}))
        return
    stem = re.sub(r"[^a-z0-9_-]+", "-",
                  os.path.splitext(os.path.basename(src))[0].lower())
    stem = stem.strip("-") or "arte"
    os.makedirs(USER_DIR, exist_ok=True)
    dest = os.path.join(USER_DIR, stem + ext)
    n = 2
    while os.path.exists(dest):
        dest = os.path.join(USER_DIR, "%s-%d%s" % (stem, n, ext))
        n += 1
    shutil.copy2(src, dest)
    final = os.path.splitext(os.path.basename(dest))[0]
    print(json.dumps({"ok": True, "id": "user:" + final,
                      "name": pretty(final), "path": dest},
                     ensure_ascii=False))


def cmd_remove(art_id):
    if not art_id.startswith("user:"):
        print(json.dumps({"ok": False,
                          "error": "so arte propria pode ser removida"}))
        return
    art = find(art_id)
    if art:
        try:
            os.remove(path_of(art))
        except OSError:
            pass
    print(json.dumps({"ok": True, "id": art_id}))


def cmd_sync():
    """Baixa os logos oficiais prontos do GitHub. Git esparso se
    houver git; senao o tarball do ramo dev, so a pasta de logos."""
    import tarfile
    import urllib.request
    tmp = os.path.join(DATA_DIR, ".sync-tmp")
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp, exist_ok=True)
    commit = ""
    try:
        src_dir = None
        if shutil.which("git"):
            clone = os.path.join(tmp, "repo")
            r = subprocess.run(
                ["git", "clone", "--depth", "1", "--filter=blob:none",
                 "--sparse", REPO + ".git", clone],
                capture_output=True, text=True, timeout=300)
            if r.returncode == 0:
                subprocess.run(
                    ["git", "-C", clone, "sparse-checkout", "set",
                     "src/logo/ascii"],
                    capture_output=True, text=True, timeout=300)
                src_dir = os.path.join(clone, "src/logo/ascii")
                commit = subprocess.run(
                    ["git", "-C", clone, "rev-parse", "HEAD"],
                    capture_output=True, text=True,
                    timeout=30).stdout.strip()
        if not src_dir or not os.path.isdir(src_dir):
            url = ("https://codeload.github.com/fastfetch-cli/fastfetch"
                   "/tar.gz/refs/heads/dev")
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=300) as resp, \
                    tarfile.open(fileobj=resp, mode="r:gz") as tar:
                for member in tar.getmembers():
                    parts = member.name.split("/")
                    if len(parts) < 5 or parts[1:4] != \
                            ["src", "logo", "ascii"] or \
                            not member.name.endswith(".txt") or \
                            not member.isfile():
                        continue
                    name = os.path.basename(member.name)
                    if not re.fullmatch(r"[a-z0-9_-]+\.txt", name):
                        continue
                    dest = os.path.join(tmp, "logos", name)
                    os.makedirs(os.path.dirname(dest), exist_ok=True)
                    with tar.extractfile(member) as fsrc, \
                            open(dest, "wb") as out:
                        shutil.copyfileobj(fsrc, out)
            src_dir = os.path.join(tmp, "logos")
        files = []
        for root, _dirs, names in os.walk(src_dir):
            for name in names:
                if name.endswith(".txt") and \
                        re.fullmatch(r"[a-z0-9_-]+\.txt", name):
                    files.append(os.path.join(root, name))
        if len(files) < 100:
            raise RuntimeError("download veio incompleto (%d artes)"
                               % len(files))
        os.makedirs(SYNC_DIR, exist_ok=True)
        for name in os.listdir(SYNC_DIR):
            os.remove(os.path.join(SYNC_DIR, name))
        for path in files:
            shutil.copy2(path, os.path.join(
                SYNC_DIR, os.path.basename(path)))
        write_index(SYNC_DIR, os.path.join(
            DATA_DIR, "synced-index.json"))
        meta = {"repo": REPO, "commit": commit,
                "count": len(files), "when": int(time.time()),
                "license": "MIT"}
        with open(os.path.join(DATA_DIR, "synced.json"), "w") as fh:
            json.dump(meta, fh)
        print(json.dumps({"ok": True, **meta}, ensure_ascii=False))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:200]}))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    arg = sys.argv[2] if len(sys.argv) > 2 else ""
    arg2 = sys.argv[3] if len(sys.argv) > 3 else ""
    if cmd == "catalog":
        cmd_catalog()
    elif cmd == "preview":
        cmd_preview(arg)
    elif cmd == "previews":
        cmd_previews([x for x in arg.split(",") if x])
    elif cmd == "apply":
        print(json.dumps(apply_art(arg, arg2), ensure_ascii=False))
    elif cmd == "apply-random":
        print(json.dumps(apply_random(arg), ensure_ascii=False))
    elif cmd == "apply-current":
        print(json.dumps(apply_current(), ensure_ascii=False))
    elif cmd == "upload":
        cmd_upload(arg)
    elif cmd == "remove":
        cmd_remove(arg)
    elif cmd == "sync":
        cmd_sync()
    else:
        sys.exit(2)
