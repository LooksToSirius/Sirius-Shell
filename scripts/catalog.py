#!/usr/bin/env python3
"""Catalogo baixavel da Sirius: fontes (Google Fonts + Nerd Fonts) e icones.

Uso:
  catalog.py fonts            -> JSON {installed:[{family,mono}], catalog:[...]}
  catalog.py font-install ID  -> baixa pra ~/.local/share/fonts/Sirius/<Familia>
  catalog.py font-remove ID   -> remove a pasta baixada pela Sirius
  catalog.py themes           -> JSON {gtk:[], icons:[], cursors:[]} instalados
  catalog.py icons            -> JSON catalogo de icones baixaveis + instalado
  catalog.py icon-install ID  -> baixa e instala em ~/.local/share/icons
Tudo reversivel: nada fora de ~/.local/share/{fonts,icons}/Sirius* e do
destino padrao dos temas de icone. Sem sudo.
"""
import concurrent.futures
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import urllib.request
import zipfile

HOME = os.path.expanduser("~")
FONT_DIR = os.path.join(HOME, ".local/share/fonts/Sirius")
ICON_DIR = os.path.join(HOME, ".local/share/icons")
CACHE = os.path.join(HOME, ".cache/sirius-shell/font-previews.json")
UA = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) SiriusShell/1.0"}

# (id gwfh, familia, categoria) — categoria: sans|serif|mono
GOOGLE_FONTS = [
    ("inter", "Inter", "sans"), ("roboto", "Roboto", "sans"),
    ("open-sans", "Open Sans", "sans"), ("lato", "Lato", "sans"),
    ("montserrat", "Montserrat", "sans"), ("poppins", "Poppins", "sans"),
    ("manrope", "Manrope", "sans"), ("work-sans", "Work Sans", "sans"),
    ("dm-sans", "DM Sans", "sans"), ("space-grotesk", "Space Grotesk", "sans"),
    ("sora", "Sora", "sans"), ("outfit", "Outfit", "sans"),
    ("plus-jakarta-sans", "Plus Jakarta Sans", "sans"),
    ("nunito", "Nunito", "sans"), ("raleway", "Raleway", "sans"),
    ("ubuntu", "Ubuntu", "sans"), ("fira-sans", "Fira Sans", "sans"),
    ("noto-sans", "Noto Sans", "sans"), ("ibm-plex-sans", "IBM Plex Sans", "sans"),
    ("rubik", "Rubik", "sans"), ("quicksand", "Quicksand", "sans"),
    ("lexend", "Lexend", "sans"), ("geist", "Geist", "sans"),
    ("playfair-display", "Playfair Display", "serif"),
    ("lora", "Lora", "serif"), ("merriweather", "Merriweather", "serif"),
    ("fraunces", "Fraunces", "serif"), ("eb-garamond", "EB Garamond", "serif"),
    ("cormorant-garamond", "Cormorant Garamond", "serif"),
    ("jetbrains-mono", "JetBrains Mono", "mono"),
    ("fira-code", "Fira Code", "mono"), ("space-mono", "Space Mono", "mono"),
    ("ibm-plex-mono", "IBM Plex Mono", "mono"),
    ("source-code-pro", "Source Code Pro", "mono"),
    ("ubuntu-mono", "Ubuntu Mono", "mono"), ("dm-mono", "DM Mono", "mono"),
    ("victor-mono", "Victor Mono", "mono"),
]
# (asset do release, familia exibida)
NERD_FONTS = [
    ("FiraCode", "FiraCode Nerd Font"), ("Hack", "Hack Nerd Font"),
    ("Iosevka", "Iosevka Nerd Font"), ("Meslo", "MesloLGS Nerd Font"),
    ("UbuntuMono", "UbuntuMono Nerd Font"),
    ("VictorMono", "VictorMono Nerd Font"),
    ("CascadiaCode", "CaskaydiaCove Nerd Font"),
    ("JetBrainsMono", "JetBrainsMono Nerd Font"),
    ("GeistMono", "GeistMono Nerd Font"),
    ("ComicShannsMono", "ComicShannsMono Nerd Font"),
    ("CascadiaMono", "CaskaydiaMono Nerd Font"),
    ("DejaVuSansMono", "DejaVuSansM Nerd Font"),
    ("LiberationMono", "LiberationMono Nerd Font"),
    ("RobotoMono", "RobotoMono Nerd Font"),
    ("Mononoki", "Mononoki Nerd Font"),
    ("Go-Mono", "GoMono Nerd Font"),
    ("Inconsolata", "Inconsolata Nerd Font"),
    ("FiraMono", "FiraMono Nerd Font"),
]

ICON_CATALOG = [
    {"id": "tela", "name": "Tela", "desc": "Flat colorido, do vinceliuice",
     "url": "https://github.com/vinceliuice/Tela-icon-theme/archive/a1fffc5bfab716bd022dd228ee96fe3965cdb33d.tar.gz",
     "dir": "Tela-icon-theme-a1fffc5bfab716bd022dd228ee96fe3965cdb33d", "sha256": "ee29a82dcc17fa89aedb2a90fbf124f55b6870232657c06dc6d06fc2c9ffd178", "check": "Tela"},
    {"id": "colloid", "name": "Colloid", "desc": "Suave e moderno, do vinceliuice",
     "url": "https://github.com/vinceliuice/Colloid-icon-theme/archive/ceac6608ecd0e40025cbc2ebbd32bf0e0f4ebc6a.tar.gz",
     "dir": "Colloid-icon-theme-ceac6608ecd0e40025cbc2ebbd32bf0e0f4ebc6a", "sha256": "3f731f9f13b1c1403893561ff92adec7b3ab07c5495f55c78c111b07a10a296e", "check": "Colloid"},
    {"id": "fluent", "name": "Fluent", "desc": "Estilo Windows 11, do vinceliuice",
     "url": "https://github.com/vinceliuice/Fluent-icon-theme/archive/c8a244f571ef8fb47812bdc9dbce76546cedce69.tar.gz",
     "dir": "Fluent-icon-theme-c8a244f571ef8fb47812bdc9dbce76546cedce69", "sha256": "07b6b593ab557e07f0a7cdb232cda99214af13fb74ad6ce1e77d666057647767", "check": "Fluent"},
    {"id": "whitesur", "name": "WhiteSur", "desc": "Estilo macOS, do vinceliuice",
     "url": "https://github.com/vinceliuice/WhiteSur-icon-theme/archive/73d8040da51a9ed74e47c7366e7e9ff437601a5c.tar.gz",
     "dir": "WhiteSur-icon-theme-73d8040da51a9ed74e47c7366e7e9ff437601a5c", "sha256": "96661649071d8a9664b40d42abea75286175234473106156e9a4b25f54e6cb0c", "check": "WhiteSur"},
]

HIDE_PREFIX = ("Noto ", "Nimbus", "URW", "C059", "D050", "P052", "Z003",
               "Standard Symbols", "OpenSymbol", "DejaVu Math")
KEEP_NOTO = {"Noto Sans", "Noto Serif", "Noto Color Emoji", "Noto Sans Mono"}


def fetch(url, timeout=60):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def installed_families():
    try:
        out = subprocess.run(
            ["fc-list", ":", "family", "spacing",
             "--format=%{family}|%{spacing}\n"],
            capture_output=True, text=True, timeout=20).stdout
    except Exception:
        out = ""
    fams = {}
    for line in out.splitlines():
        if "|" not in line:
            continue
        fam, spacing = line.rsplit("|", 1)
        fam = fam.split(",")[0].strip()
        if not fam or fam in fams:
            continue
        if fam.startswith(HIDE_PREFIX) and fam not in KEEP_NOTO:
            continue
        if fam.endswith(("Thin", "Light", "Medium", "SemiBold", "Bold",
                         "ExtraBold", "Black")) and " " in fam:
            continue  # variante de peso virando familia separada
        fams[fam] = spacing.strip() == "100" or "Mono" in fam or "Code" in fam
    return [{"family": f, "mono": m} for f, m in sorted(fams.items())]


def preview_urls():
    """URL do TTF regular de cada fonte Google (pra FontLoader na previa)."""
    try:
        with open(CACHE) as fh:
            cache = json.load(fh)
    except Exception:
        cache = {}
    missing = [fid for fid, _, _ in GOOGLE_FONTS if fid not in cache]
    if missing:
        def one(fid):
            family = next(f for i, f, _ in GOOGLE_FONTS if i == fid)
            try:
                css = fetch("https://fonts.googleapis.com/css2?family=" +
                            family.replace(" ", "+") + ":wght@400",
                            20).decode()
                m = re.search(r"url\((https://[^)]+\.ttf)\)", css)
                return fid, m.group(1) if m else ""
            except Exception:
                return fid, ""
        with concurrent.futures.ThreadPoolExecutor(8) as ex:
            for fid, url in ex.map(one, missing):
                if url:
                    cache[fid] = url
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        with open(CACHE, "w") as fh:
            json.dump(cache, fh)
    return cache


def cmd_fonts():
    inst = installed_families()
    inst_names = {i["family"].lower() for i in inst}
    previews = preview_urls()
    catalog = []
    for fid, family, cat in GOOGLE_FONTS:
        catalog.append({
            "id": "g:" + fid, "family": family, "category": cat,
            "source": "Google Fonts",
            "installed": family.lower() in inst_names,
            "downloaded": os.path.isdir(os.path.join(FONT_DIR, family)),
            "preview": previews.get(fid, "")})
    for asset, family in NERD_FONTS:
        catalog.append({
            "id": "n:" + asset, "family": family, "category": "nerd",
            "source": "Nerd Fonts",
            "installed": family.lower() in inst_names,
            "downloaded": os.path.isdir(os.path.join(FONT_DIR, family)),
            "preview": ""})
    print(json.dumps({"installed": inst, "catalog": catalog}))


def font_family_of(fid):
    kind, _, key = fid.partition(":")
    if kind == "g":
        for gid, family, _ in GOOGLE_FONTS:
            if gid == key:
                return family
    else:
        for asset, family in NERD_FONTS:
            if asset == key:
                return family
    return None


def cmd_font_install(fid):
    family = font_family_of(fid)
    if not family:
        print(json.dumps({"ok": False, "error": "fonte desconhecida"}))
        return
    kind, _, key = fid.partition(":")
    dest = os.path.join(FONT_DIR, family)
    os.makedirs(dest, exist_ok=True)
    try:
        if kind == "g":
            # CSS2 com UA antigo devolve TTF estatico por peso, familia certa
            got = []
            for weights in ("400;500;700", "400;700", "400"):
                try:
                    css = fetch("https://fonts.googleapis.com/css2?family=" +
                                family.replace(" ", "+") +
                                ":wght@" + weights, 30).decode()
                except Exception:
                    continue
                got = re.findall(
                    r"font-weight:\s*(\d+);[^}]*url\((https://[^)]+\.ttf)\)",
                    css)
                if got:
                    break
            if not got:
                raise RuntimeError("Google Fonts nao devolveu TTF")
            for weight, url in got:
                name = family.replace(" ", "") + "-" + weight + ".ttf"
                with open(os.path.join(dest, name), "wb") as fh:
                    fh.write(fetch(url, 60))
        else:
            url = ("https://github.com/ryanoasis/nerd-fonts/releases/"
                   f"latest/download/{key}.zip")
            blob = fetch(url, 180)
            kept = 0
            with zipfile.ZipFile(io.BytesIO(blob)) as z:
                for name in z.namelist():
                    base = os.path.basename(name)
                    low = base.lower()
                    if not low.endswith((".ttf", ".otf")):
                        continue
                    if "italic" in low or "oblique" in low:
                        continue
                    if not any(w in low for w in
                               ("regular", "bold", "medium")):
                        continue
                    if "propo" in low:
                        continue
                    with open(os.path.join(dest, base), "wb") as fh:
                        fh.write(z.read(name))
                    kept += 1
                    if kept >= 14:
                        break
        subprocess.run(["fc-cache", "-f", dest], capture_output=True,
                       timeout=60)
        files = os.listdir(dest)
        print(json.dumps({"ok": bool(files), "family": family,
                          "files": len(files)}))
    except Exception as e:  # rede fora, zip quebrado etc.
        shutil.rmtree(dest, ignore_errors=True)
        print(json.dumps({"ok": False, "error": str(e)[:160]}))


def cmd_font_remove(fid):
    family = font_family_of(fid)
    if not family:
        print(json.dumps({"ok": False}))
        return
    dest = os.path.join(FONT_DIR, family)
    shutil.rmtree(dest, ignore_errors=True)
    subprocess.run(["fc-cache", "-f", FONT_DIR], capture_output=True,
                   timeout=60)
    print(json.dumps({"ok": True, "family": family}))


def list_themes(sub, marker):
    found = {}
    for base in (os.path.join(HOME, ".local/share", sub),
                 os.path.join("/usr/share", sub)):
        if not os.path.isdir(base):
            continue
        for name in sorted(os.listdir(base)):
            path = os.path.join(base, name)
            if name in found or not os.path.isdir(path):
                continue
            if marker == "gtk" and name in ("Default", "Emacs"):
                continue
            if marker == "gtk" and not (os.path.isdir(
                    os.path.join(path, "gtk-3.0")) or os.path.isdir(
                    os.path.join(path, "gtk-4.0"))):
                continue
            if marker == "icons":
                if name.startswith("Bibata") or name in (
                        "default", "hicolor", "impasto"):
                    continue
                if not os.path.exists(os.path.join(path, "index.theme")):
                    continue
            if marker == "cursors" and not os.path.isdir(
                    os.path.join(path, "cursors")):
                continue
            found[name] = True
    return sorted(found)


def cmd_themes():
    print(json.dumps({
        "gtk": list_themes("themes", "gtk"),
        "icons": list_themes("icons", "icons"),
        "cursors": list_themes("icons", "cursors")}))


def cmd_icons():
    inst = set(list_themes("icons", "icons"))
    out = []
    for item in ICON_CATALOG:
        entry = dict(item)
        entry.pop("url"); entry.pop("dir"); entry.pop("sha256", None)
        entry["installed"] = any(n.startswith(item["check"]) for n in inst)
        out.append(entry)
    print(json.dumps({"catalog": out}))


def cmd_icon_install(iid):
    item = next((i for i in ICON_CATALOG if i["id"] == iid), None)
    if not item:
        print(json.dumps({"ok": False, "error": "tema desconhecido"}))
        return
    tmp = os.path.join(HOME, ".cache/sirius-shell/icon-" + iid)
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp, exist_ok=True)
    try:
        blob = fetch(item["url"], 240)
        # Commit fixado + hash conferido ANTES de extrair/rodar
        # install.sh: baixar master e executar sem verificar era
        # confiar cegamente no upstream do dia.
        digest = hashlib.sha256(blob).hexdigest()
        if digest != item["sha256"]:
            print(json.dumps({"ok": False,
                              "error": "hash nao confere, instalacao abortada"}))
            return
        with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as tar:
            tar.extractall(tmp, filter="data")
        src = os.path.join(tmp, item["dir"])
        os.makedirs(ICON_DIR, exist_ok=True)
        # install.sh do vinceliuice: -d destino; variantes padrao
        r = subprocess.run(["./install.sh", "-d", ICON_DIR], cwd=src,
                           capture_output=True, text=True, timeout=300)
        inst = [n for n in list_themes("icons", "icons")
                if n.startswith(item["check"])]
        print(json.dumps({"ok": bool(inst), "themes": inst,
                          "log": (r.stdout + r.stderr)[-200:]}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:160]}))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    arg = sys.argv[2] if len(sys.argv) > 2 else ""
    {"fonts": cmd_fonts, "themes": cmd_themes, "icons": cmd_icons}.get(
        cmd, lambda: None)()
    if cmd == "font-install":
        cmd_font_install(arg)
    elif cmd == "font-remove":
        cmd_font_remove(arg)
    elif cmd == "icon-install":
        cmd_icon_install(arg)
