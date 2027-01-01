#!/usr/bin/env python3
"""Sirius Editorial no Spicetify — leve, reversível, seguindo a Sirius.

Uso:
  spicetify.py apply [--no-restart]  aplica o tema escolhido nas configurações
  spicetify.py sync                  regenera a paleta (troca de wallpaper)
  spicetify.py status                JSON com estado atual

Tema Sirius Editorial + temas que a pessoa já tiver instalados em
~/.config/spicetify/Themes (listados nas Configurações). Ajustes do nosso
tema (acento, tom, material, densidade, cantos, fonte) aplicam em tempo
real: generate + `spicetify refresh -n` atualiza o xpui e o theme.js
mínimo do Sirius percebe e troca o CSS sem reiniciar o Spotify.
"""
import json, os, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
SHELL = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL, "config/settings.json")
COLORS = os.path.join(HOME, ".local/state/sirius-shell/colors.json")
SPICE = os.path.join(HOME, ".config/spicetify")
CONF = os.path.join(SPICE, "config-xpui.ini")
THEME_DIR = os.path.join(SPICE, "Themes/Sirius")
SRC = os.path.join(SHELL, "assets/spicetify/Sirius")
BACKUP = os.path.join(HOME, "rice-backup/sirius-settings-20261229")

def cfg():
    try: return json.load(open(SETTINGS))
    except Exception: return {}

def backup(path):
    if not os.path.exists(path): return
    os.makedirs(BACKUP, exist_ok=True)
    dst = os.path.join(BACKUP, path.replace(HOME + "/", "").replace("/", "_"))
    if not os.path.exists(dst): shutil.copy2(path, dst)

def run(*args):
    env = dict(os.environ)
    env.setdefault("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    env.setdefault("WAYLAND_DISPLAY", "wayland-1")
    return subprocess.run(args, capture_output=True, text=True, env=env)

# ---------- cor ----------
def rgb(hexs):
    h = (hexs or "#000000").lstrip("#")
    if len(h) == 8: h = h[2:]
    return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))
def hexof(t):
    return "".join(f"{max(0, min(255, round(v))):02X}" for v in t)
def mix(a, b, t):
    A, B = rgb(a), rgb(b)
    return "#" + hexof(tuple(A[i] + (B[i] - A[i]) * t for i in range(3)))
def lum(hexs):
    r, g, b = (v / 255 for v in rgb(hexs))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def palette(c):
    """Paleta efetiva da Sirius: wallpaper (matugen), preset ou custom."""
    mode = c.get("mode", "dark")
    source = c.get("themeSource", "wallpaper")
    if source == "custom":
        cc = c.get("customColors") or {}
        bg = cc.get("background", "#141013"); surf = cc.get("surface", "#211a1e")
        text = cc.get("text", "#f1e6e2")
        return {"background": bg, "surface": surf,
                "surfaceVariant": mix(surf, text, 0.22),
                "primary": cc.get("primary", "#ffb4a3"),
                "secondary": cc.get("accent", "#dbc58c"),
                "text": text, "textVariant": mix(text, bg, 0.32),
                "outline": mix(surf, text, 0.45), "error": "#ffb4ab"}
    if source == "preset":
        p = preset_palette(c.get("themePreset", "sirius-noite"), mode)
        if p: return p
    try:
        colors = json.load(open(COLORS))["colors"]
        pick = lambda k, fb: (colors.get(k) or {}).get(mode) \
            or (colors.get(k) or {}).get("dark") or fb
        return {"background": pick("background", "#121318"),
                "surface": pick("surface", "#1a1b21"),
                "surfaceVariant": pick("surface_variant", "#45464f"),
                "primary": pick("primary", "#b2c5ff"),
                "secondary": pick("secondary", "#c0c6dd"),
                "text": pick("on_surface", "#e3e2e9"),
                "textVariant": pick("on_surface_variant", "#c5c6d0"),
                "outline": pick("outline", "#8f909a"),
                "error": pick("error", "#ffb4ab")}
    except Exception:
        return {"background": "#121318", "surface": "#1a1b21",
                "surfaceVariant": "#45464f", "primary": "#b2c5ff",
                "secondary": "#c0c6dd", "text": "#e3e2e9",
                "textVariant": "#c5c6d0", "outline": "#8f909a",
                "error": "#ffb4ab"}

def preset_palette(pid, mode):
    """Lê o preset direto do Theme.qml (fonte única, sem duplicar paleta)."""
    try: src = open(os.path.join(SHELL, "theme/Theme.qml")).read()
    except Exception: return None
    starts = [m.start() for m in re.finditer(r'\{\s*id:\s*"', src)]
    for i, s in enumerate(starts):
        block = src[s:starts[i + 1] if i + 1 < len(starts) else len(src)]
        if not re.match(r'\{\s*id:\s*"' + re.escape(pid) + r'"', block):
            continue
        if mode == "light" and "light:" in block:
            block = block[block.index("light:"):]
        get = lambda k, fb: (re.search(r'\b' + k + r':\s*"(#[0-9a-fA-F]{6})"',
                                       block) or [None, fb])[1]
        return {"background": get("background", "#121318"),
                "surface": get("surface", "#1a1b21"),
                "surfaceVariant": get("surfaceVariant", "#45464f"),
                "primary": get("primary", "#b2c5ff"),
                "secondary": get("secondary", "#c0c6dd"),
                "text": get("text", "#e3e2e9"),
                "textVariant": get("textVariant", "#c5c6d0"),
                "outline": get("outline", "#8f909a"),
                "error": get("error", "#ffb4ab")}
    return None

# ---------- geração ----------
def generate(c, pal=None):
    # pal: paleta efetiva vinda da shell (theme-sync), sem reler
    # settings/colors.json/Theme.qml a cada troca.
    p = (pal or palette(c)) if c.get("sysSpicetifyFollow", True) else palette(
        {**c, "themeSource": "preset", "themePreset": "sirius-noite"})
    bg, surf, text = p["background"], p["surface"], p["text"]
    # Ajustes de cor do tema (Configurações): acento e tom de superfície.
    accents = {"verde": "#7fd6a8", "azul": "#8ab8ff", "rosa": "#ffb0d1",
               "ambar": "#f2c078", "violeta": "#c0a8ff", "vermelho": "#ff9d8a"}
    accent = accents.get(c.get("sysSpicetifyAccent", "paleta"), p["primary"])
    tone = c.get("sysSpicetifyTone", "paleta")
    if tone == "preto":
        bg, surf = "#030308", "#0b0b12"
    elif tone == "cinza":
        bg = mix(bg, "#8a8a92", 0.28); surf = mix(surf, "#8a8a92", 0.28)
    light = lum(bg) > 0.55
    scheme = {
        "text": text, "subtext": p["textVariant"], "main": bg,
        "main-elevated": mix(bg, text, 0.05),
        "highlight": mix(bg, text, 0.09),
        "highlight-elevated": mix(bg, text, 0.14),
        "sidebar": mix(bg, "#ffffff" if light else "#000000", 0.35),
        "player": mix(mix(bg, surf, 0.65), text, 0.035),
        "card": mix(mix(bg, surf, 0.8), text, 0.025),
        "shadow": "#000000", "selected-row": text,
        "button": accent,
        "button-active": mix(accent, text, 0.22),
        "button-disabled": p["outline"],
        "tab-active": mix(bg, text, 0.14),
        "notification": p["secondary"],
        "notification-error": p["error"], "misc": p["outline"],
    }
    os.makedirs(THEME_DIR, exist_ok=True)
    lines = ["; Sirius Editorial — gerado pela Sirius Shell. Não editar à mão.",
             "; Paleta: " + ("clara" if light else "escura") +
             ", fonte " + str(c.get("themeSource", "wallpaper")), "", "[Sirius]"]
    lines += [f"{k:<20} = {hexof(rgb(v))}" for k, v in scheme.items()]
    write_atomic(os.path.join(THEME_DIR, "color.ini"), "\n".join(lines) + "\n")

    style = c.get("sysSpicetifyStyle", "editorial")
    density = {"editorial": (7, 16), "compacto": (3, 10), "arejado": (11, 22)}
    row_pad, card_pad = density.get(style, density["editorial"])
    corners = c.get("sysSpicetifyCorners", "suaves")
    radius, radius_sm = (14, 8) if corners == "suaves" else (4, 3)
    # Fonte moderna sem serifa, a mesma da shell por padrao (Geist).
    fonts = {
        "geist": '"Geist", "Inter", "Helvetica Neue", Arial, sans-serif',
        "inter": '"Inter", "Geist", "Helvetica Neue", Arial, sans-serif',
        "space-grotesk": '"Space Grotesk", "Geist", "Inter", sans-serif',
    }
    display = fonts.get(c.get("sysSpicetifyFont", "geist"), fonts["geist"])
    material = c.get("sysSpicetifyMaterial", "vidro")
    # blur(14px) em vez de 18px: mesmo vidro fosco sobre fundo
    # escuro, menos area de amostragem por repaint no Liverpool.
    blur, glass = {"vidro": ("blur(14px) saturate(1.25)", "78%"),
                   "solido": ("none", "100%"),
                   "translucido": ("none", "82%")}.get(
                       material, ("blur(14px) saturate(1.25)", "78%"))
    extras = ""
    if c.get("sysSpicetifyHideExtras", False):
        extras = ("/* Extras ocultos (opção da Sirius) */\n"
                  '[data-testid="home-page"] [data-testid="podcast-card"],\n'
                  ".main-home-homeHeader + div [href*='/episode/'],\n"
                  ".main-buddyFeed-container, .main-whatsNewFeed-container,\n"
                  "[aria-label='Amigos'], [aria-label='Friend Activity'] "
                  "{ display: none !important; }\n")
    css = open(os.path.join(SRC, "user.css")).read()
    css = (css.replace("__RADIUS_SM__", str(radius_sm))
              .replace("__RADIUS__", str(radius))
              .replace("__ROW_PAD__", str(row_pad))
              .replace("__CARD_PAD__", str(card_pad))
              .replace("__DISPLAY_FONT__", display)
              .replace("__UI_FONT__", display)
              .replace("__BLUR__", blur)
              .replace("__GLASS__", glass)
              .replace("__EXTRAS__", extras))
    write_atomic(os.path.join(THEME_DIR, "user.css"), css)
    # theme.js mínimo de live-reload (polling local, sem rede externa).
    src_js = os.path.join(SRC, "theme.js")
    if os.path.exists(src_js):
        write_atomic(os.path.join(THEME_DIR, "theme.js"), open(src_js).read())
    return scheme

def write_atomic(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w") as f: f.write(text)
    os.replace(tmp, path)

def set_conf(theme, scheme, inject_js=True):
    backup(CONF)
    txt = open(CONF).read()
    txt = re.sub(r"(?m)^current_theme\s*=.*$",
                 f"current_theme          = {theme}", txt)
    txt = re.sub(r"(?m)^color_scheme\s*=.*$",
                 f"color_scheme           = {scheme}", txt)
    txt = re.sub(r"(?m)^inject_theme_js\s*=.*$",
                 "inject_theme_js        = " + ("1" if inject_js else "0"), txt)
    write_atomic(CONF, txt)

def current():
    try:
        txt = open(CONF).read()
        theme = re.search(r"(?m)^current_theme\s*=\s*(\S+)", txt)
        scheme = re.search(r"(?m)^color_scheme\s*=\s*(\S+)", txt)
        return (theme.group(1) if theme else "",
                scheme.group(1) if scheme else "")
    except Exception:
        return ("", "")

def installed_themes():
    """Temas em ~/.config/spicetify/Themes: o nosso + os da pessoa."""
    root = os.path.join(SPICE, "Themes")
    out = []
    try: names = sorted(os.listdir(root))
    except Exception: names = []
    for name in names:
        d = os.path.join(root, name)
        if not os.path.isdir(d): continue
        schemes = []
        try:
            schemes = re.findall(r"(?m)^\[([^\]]+)\]",
                                 open(os.path.join(d, "color.ini")).read())
        except Exception: pass
        out.append({"id": "sirius" if name == "Sirius" else name,
                    "name": "Sirius Editorial" if name == "Sirius" else name,
                    "schemes": schemes,
                    "hasJs": os.path.exists(os.path.join(d, "theme.js"))})
    if not any(t["id"] == "sirius" for t in out):
        out.insert(0, {"id": "sirius", "name": "Sirius Editorial",
                       "schemes": ["Sirius"], "hasJs": True})
    return out

def apply(no_restart=True):
    if not shutil.which("spicetify") and not os.path.exists(
            os.path.join(HOME, ".local/bin/spicetify")):
        print("spicetify: not installed; the installer offers it "
              "(./install.sh --with-optional), theme stays off")
        return 1
    """Aplica sem reiniciar o Spotify (tempo real via refresh + live-reload).

    A primeira instalação do theme.js só entra no próximo reload/abertura
    do Spotify; depois disso, todo ajuste aplica na hora.
    """
    c = cfg()
    choice = c.get("sysSpicetifyTheme", "sirius")
    if choice == "sirius":
        generate(c); set_conf("Sirius", "Sirius", inject_js=True)
    else:
        themes = {t["id"]: t for t in installed_themes()}
        t = themes.get(choice)
        if not t:
            print("spicetify: tema nao instalado:", choice); return 1
        scheme = c.get("sysSpicetifyScheme", "")
        if scheme not in t["schemes"]:
            scheme = t["schemes"][0] if t["schemes"] else ""
        set_conf(choice, scheme, inject_js=t["hasJs"])
    # apply -n escreve o xpui; refresh -n garante css/cores novos no xpui
    # para o live-reload perceber. Nenhum dos dois reinicia o processo.
    r = run("spicetify", "apply", "-n")
    print((r.stdout or r.stderr)[-400:])
    r2 = run("spicetify", "refresh", "-n")
    print((r2.stdout or r2.stderr)[-300:])
    print("spicetify:", choice, current())
    return r.returncode

def sync(c=None, pal=None):
    c = cfg() if c is None else c
    if c.get("sysSpicetifyTheme") != "sirius" or \
            not c.get("sysSpicetifyFollow", True):
        print("spicetify sync: inativo"); return 0
    generate(c, pal)
    if current()[0] == "Sirius":
        # refresh sem restart + live-reload: paleta nova na hora,
        # sem interromper a música na troca de wallpaper.
        r = run("spicetify", "refresh", "-n")
        print((r.stdout or r.stderr)[-300:])
    print("spicetify sync: paleta regenerada")
    return 0

if __name__ == "__main__":
    a = sys.argv[1:]
    cmd = a[0] if a else "status"
    if cmd == "apply": sys.exit(apply("--no-restart" in a))
    if cmd == "sync": sys.exit(sync())
    c = cfg(); theme, scheme = current()
    print(json.dumps({"theme": theme, "scheme": scheme,
                      "choice": c.get("sysSpicetifyTheme", "sirius"),
                      "themes": installed_themes(),
                      "follow": c.get("sysSpicetifyFollow", True),
                      "style": c.get("sysSpicetifyStyle", "editorial")},
                     ensure_ascii=False))
