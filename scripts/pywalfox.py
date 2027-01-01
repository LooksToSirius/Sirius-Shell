#!/usr/bin/env python3
"""Tema dinâmico dos navegadores seguindo o tema da Sirius Shell.

Uso:
  pywalfox.py sync                 regenera cores/tema da paleta efetiva
  pywalfox.py on|off [navegador]   liga/desliga (firefox|zen|chromium;
                                   sem navegador = firefox, compatibilidade)
  pywalfox.py install <navegador>  instala se faltar (JSON na saída):
                                   firefox/chromium via pacman no Kitty
                                   (senha digitada pelo usuário, nunca vista),
                                   zen via tarball oficial sem sudo
  pywalfox.py status               JSON com estado de cada navegador

Firefox e Zen usam pywalfox (extensão + native host; daemon via
`uv tool install pywalfox`). Chromium usa um tema gerado em
~/.local/share/sirius-shell/chromium-theme, carregado uma vez em
chrome://extensions (modo desenvolvedor); a paleta nova vale ao reabrir.
A paleta é a mesma do Spicetify (scripts/spicetify.py: wallpaper via
matugen, preset ou custom, claro ou escuro) — tema da shell.
"""
import importlib.util, json, os, shutil, socket, subprocess, sys
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from sirius_i18n import tr
import shlex
# tarfile/urllib so no install(): importar na sincronizacao
# de tema custava dezenas de ms a toa a cada troca.

HOME = os.path.expanduser("~")
SHELL = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WAL_DIR = os.path.join(HOME, ".cache/wal")
WAL = os.path.join(WAL_DIR, "colors.json")
BIN = shutil.which("pywalfox") or os.path.join(HOME, ".local/bin/pywalfox")
STATE = os.path.join(HOME, ".local/state/sirius-shell")
CHROMIUM_THEME = os.path.join(HOME, ".local/share/sirius-shell/chromium-theme")
EXT_ID = "pywalfox@frewacom.org"
EXT_URL = "https://addons.mozilla.org/firefox/downloads/latest/pywalfox/latest.xpi"
ZEN_URL = ("https://github.com/zen-browser/desktop/releases/latest/download/"
           "zen.linux-x86_64.tar.xz")

BROWSERS = {
    "firefox": {
        "name": "Firefox", "bins": ["firefox"], "pkg": "firefox",
        "config_key": "sysFirefoxDynamic",
        "host_dirs": [os.path.join(HOME, ".mozilla/native-messaging-hosts"),
                      os.path.join(HOME, ".config/mozilla/native-messaging-hosts")],
        "profile_roots": [os.path.join(HOME, ".config/mozilla/firefox"),
                          os.path.join(HOME, ".mozilla/firefox")],
    },
    "zen": {
        "name": "Zen", "bins": ["zen-browser", "zen"], "pkg": None,
        "config_key": "sysZenDynamic",
        "host_dirs": [os.path.join(HOME, ".zen/native-messaging-hosts"),
                      os.path.join(HOME, ".config/zen/native-messaging-hosts")],
        "profile_roots": [os.path.join(HOME, ".config/zen"),
                          os.path.join(HOME, ".zen")],
    },
    "chromium": {
        "name": "Chromium", "bins": ["chromium", "chromium-browser"],
        "pkg": "chromium", "config_key": "sysChromiumDynamic",
        "host_dirs": [], "profile_roots": [],
    },
}

def _spicetify():
    spec = importlib.util.spec_from_file_location(
        "sirius_spicetify", os.path.join(SHELL, "scripts/spicetify.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

sp = _spicetify()
cfg, palette, mix, lum = sp.cfg, sp.palette, sp.mix, sp.lum

def installed(bid):
    for b in BROWSERS[bid]["bins"]:
        if shutil.which(b) or os.path.exists(os.path.join(HOME, ".local/bin", b)):
            return True
    return False

def enabled(c, bid):
    return c.get(BROWSERS[bid]["config_key"], True) is not False

# ---------- cores (pywal) ----------
def generate(c, pal=None):
    p = pal or palette(c)
    bg, text = p["background"], p["text"]
    light = lum(bg) > 0.55
    away = "#ffffff" if light else "#000000"
    accent2 = mix(p["secondary"], p["primary"], 0.35)
    wal = {
        "wallpaper": _wallpaper(), "alpha": "100",
        "special": {"background": bg, "foreground": text,
                    "cursor": p["primary"]},
        "colors": {
            "color0": mix(bg, away, 0.30), "color1": p["error"],
            "color2": p["secondary"], "color3": accent2,
            "color4": p["primary"],
            "color5": mix(p["primary"], p["secondary"], 0.5),
            "color6": mix(p["primary"], text, 0.25),
            "color7": p["textVariant"], "color8": p["outline"],
            "color9": mix(p["error"], text, 0.30),
            "color10": mix(p["secondary"], text, 0.30),
            "color11": mix(accent2, text, 0.30),
            "color12": mix(p["primary"], text, 0.45),
            "color13": mix(p["secondary"], p["primary"], 0.5),
            "color14": mix(p["primary"], bg, 0.35), "color15": text,
        },
        "_sirius": {"source": c.get("themeSource", "wallpaper"),
                    "mode": "light" if light else "dark"},
    }
    os.makedirs(WAL_DIR, exist_ok=True)
    if os.path.exists(WAL) and not os.path.exists(WAL + ".pre-sirius"):
        try:
            if "_sirius" not in json.load(open(WAL)):
                shutil.copy2(WAL, WAL + ".pre-sirius")
        except Exception:
            shutil.copy2(WAL, WAL + ".pre-sirius")
    tmp = WAL + ".tmp"
    with open(tmp, "w") as f:
        json.dump(wal, f, indent=2)
    os.replace(tmp, WAL)
    return p, light

def _wallpaper():
    try:
        return open(os.path.join(STATE, "current-wallpaper")).read().strip()
    except Exception:
        return ""

def _run(*args):
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=20)
        return (r.stdout + r.stderr).strip()
    except Exception as e:
        return str(e)

# ---------- Chromium: tema gerado ----------
def _rgb(hexs):
    h = hexs.lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]

def chromium_theme(p, light):
    bg, surf, text = p["background"], p["surface"], p["text"]
    away = "#ffffff" if light else "#000000"
    manifest = {
        "manifest_version": 3,
        "name": "Sirius Shell",
        "description": "Tema gerado pela Sirius Shell a partir da paleta atual.",
        "version": "1.0",
        "theme": {
            "colors": {
                "frame": _rgb(mix(bg, away, 0.30)),
                "frame_inactive": _rgb(mix(bg, away, 0.42)),
                "toolbar": _rgb(bg),
                "tab_text": _rgb(text),
                "tab_background_text": _rgb(p["textVariant"]),
                "bookmark_text": _rgb(text),
                "ntp_background": _rgb(bg),
                "ntp_text": _rgb(text),
                "ntp_link": _rgb(p["primary"]),
                "button_background": _rgb(surf),
                "toolbar_button_icon": _rgb(p["textVariant"]),
                "omnibox_background": _rgb(surf),
                "omnibox_text": _rgb(text),
            },
            "tints": {"buttons": [0.6, 0.5, 0.5]},
            "properties": {"ntp_background_alignment": "center"},
        },
    }
    os.makedirs(CHROMIUM_THEME, exist_ok=True)
    tmp = os.path.join(CHROMIUM_THEME, "manifest.json.tmp")
    with open(tmp, "w") as f:
        json.dump(manifest, f, indent=2)
    os.replace(tmp, os.path.join(CHROMIUM_THEME, "manifest.json"))

# ---------- Firefox/Zen: native host + extensão ----------
def _manifests(bid):
    return [os.path.join(d, "pywalfox.json")
            for d in BROWSERS[bid]["host_dirs"]]

def _default_profile(bid):
    import configparser
    for root in BROWSERS[bid]["profile_roots"]:
        ini = os.path.join(root, "profiles.ini")
        if not os.path.exists(ini):
            continue
        cp = configparser.ConfigParser()
        try:
            cp.read(ini)
        except Exception:
            continue
        chosen = None
        for sec in cp.sections():
            if sec.startswith("Install") and cp.has_option(sec, "Default"):
                chosen = cp.get(sec, "Default")
            elif sec.startswith("Profile") and cp.get(sec, "Default", fallback="") == "1":
                chosen = chosen or cp.get(sec, "Path", fallback=None)
        if chosen:
            path = chosen if os.path.isabs(chosen) else os.path.join(root, chosen)
            if os.path.isdir(path):
                return path
    return None

def _ensure_extension(bid):
    """Extensão pywalfox no perfil: copia de outro perfil ou baixa da AMO."""
    profile = _default_profile(bid)
    if not profile:
        return "sem perfil ainda (abra o navegador uma vez)"
    dst = os.path.join(profile, "extensions", EXT_ID + ".xpi")
    if os.path.exists(dst):
        return "extensão presente"
    for other in ("firefox", "zen"):
        src_profile = _default_profile(other)
        if src_profile:
            src = os.path.join(src_profile, "extensions", EXT_ID + ".xpi")
            if os.path.exists(src):
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.copy2(src, dst)
                return "extensão copiada do perfil do " + other
    try:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        subprocess.run(["curl", "-fsSL", "--max-time", "60", "-o", dst,
                        EXT_URL], check=True, capture_output=True)
        return "extensão baixada da AMO"
    except Exception as e:
        return "extensão não instalada (%s)" % str(e)[:80]

def _host_on(bid):
    restored = False
    for host in _manifests(bid):
        if os.path.exists(host + ".sirius-off") and not os.path.exists(host):
            os.rename(host + ".sirius-off", host)
            restored = True
    if not any(os.path.exists(h) for h in _manifests(bid)):
        # Manifesto do outro navegador serve (mesmo daemon/extensão).
        src = None
        for other in ("firefox", "zen"):
            src = next((h for h in _manifests(other) if os.path.exists(h)), None)
            if src:
                break
        if not src and os.path.exists(BIN):
            _run(BIN, "install")
            src = next((h for h in _manifests("firefox")
                        if os.path.exists(h)), None)
        if src:
            for host in _manifests(bid):
                os.makedirs(os.path.dirname(host), exist_ok=True)
                shutil.copy2(src, host)
    return restored

def _host_off(bid):
    for host in _manifests(bid):
        if os.path.exists(host):
            os.replace(host, host + ".sirius-off")

# ---------- comandos ----------
def _save_theme_mode(light):
    """theme_mode persistido, igual ao save_settings do daemon.

    O CLI `pywalfox dark|light` so faz isso e avisa o daemon pelo
    socket; subir o CLI (Python) duas vezes por troca de tema com
    o navegador fechado custava ~1s na Liverpool.
    """
    cfg_dir = os.path.join(os.environ.get("XDG_CONFIG_HOME")
                           or os.path.join(HOME, ".config"), "pywalfox")
    path = os.path.join(cfg_dir, "config.json")
    data = {}
    try:
        data = json.load(open(path))
    except Exception:
        data = {}
    data["theme_mode"] = "light" if light else "dark"
    os.makedirs(cfg_dir, exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2)
    os.replace(tmp, path)

def _notify_daemon(light):
    """Avisa o daemon vivo pelo mesmo socket datagrama do CLI.

    Sem navegador aberto nao ha daemon: o modo e as cores ficam
    gravados e valem na proxima abertura. Socket velho no /tmp
    falha no envio e e ignorado.
    """
    # Mesmo caminho do daemon (tempfile.gettempdir), sem importar
    # tempfile so pra isso na sincronizacao de tema.
    path = os.path.join(os.environ.get("TMPDIR", "/tmp"),
                        "pywalfox_socket_%d" % os.getuid())
    if not os.path.exists(path):
        return False
    try:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        sock.settimeout(0.2)
        sock.connect(path)
        sock.send(("theme:mode:" + ("light" if light else "dark"))
                  .encode("utf-8"))
        sock.send(b"action:update")
        sock.close()
        return True
    except Exception:
        return False

def sync(force=False, c=None, pal=None):
    c = cfg() if c is None else c
    p, light = generate(c, pal)
    done = []
    if force or enabled(c, "firefox") or enabled(c, "zen"):
        _save_theme_mode(light)
        _notify_daemon(light)
        done.append("pywalfox")
    # Chromium nao instalado nao ganha tema gerado a cada troca;
    # instalar depois sincroniza na proxima troca ou no ligar.
    if force or (enabled(c, "chromium") and installed("chromium")):
        chromium_theme(p, light)
        done.append("chromium")
    print("browser-theme sync", "claro" if light else "escuro", "+".join(done))

def on(bid="firefox"):
    if bid == "chromium":
        p, light = generate(cfg())
        chromium_theme(p, light)
        print("chromium on: tema em", CHROMIUM_THEME)
        return
    restored = _host_on(bid)
    ext = _ensure_extension(bid)
    print(bid, "on", "restaurado" if restored else "host presente", "|", ext)
    sync(force=True)

def off(bid="firefox"):
    if bid == "chromium":
        if os.path.isdir(CHROMIUM_THEME):
            shutil.rmtree(CHROMIUM_THEME + ".sirius-off", ignore_errors=True)
            os.replace(CHROMIUM_THEME, CHROMIUM_THEME + ".sirius-off")
        print("chromium off (tema movido pra .sirius-off)")
        return
    _host_off(bid)
    print(bid, "off (host movido pra .sirius-off)")

def _session_env():
    env = dict(os.environ)
    env.setdefault("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
    if "WAYLAND_DISPLAY" not in env:
        try:
            for f in sorted(os.listdir(env["XDG_RUNTIME_DIR"])):
                if f.startswith("wayland-") and not f.endswith(".lock"):
                    env["WAYLAND_DISPLAY"] = f
                    break
        except Exception:
            pass
    env.setdefault("DISPLAY", ":0")
    return env

def install(bid):
    import tarfile
    b = BROWSERS[bid]
    if installed(bid):
        print(json.dumps({"ok": True, "id": bid, "already": True}))
        return
    if bid == "zen":
        # Tarball oficial sem sudo, igual ao WezTerm AppImage.
        try:
            dest = os.path.join(HOME, ".local/opt/zen")
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            tar_path = "/tmp/zen.linux-x86_64.tar.xz"
            subprocess.run(["curl", "-fsSL", "--max-time", "600", "-o",
                            tar_path, ZEN_URL], check=True,
                           capture_output=True)
            shutil.rmtree(dest, ignore_errors=True)
            os.makedirs(dest)
            with tarfile.open(tar_path) as tar:
                tar.extractall(dest, filter="data")
            inner = os.path.join(dest, "zen")
            exe = os.path.join(inner, "zen")
            if not os.path.exists(exe):
                raise RuntimeError("executável não encontrado no tarball")
            os.makedirs(os.path.join(HOME, ".local/bin"), exist_ok=True)
            link = os.path.join(HOME, ".local/bin/zen-browser")
            if os.path.lexists(link):
                os.remove(link)
            os.symlink(exe, link)
            apps = os.path.join(HOME, ".local/share/applications")
            os.makedirs(apps, exist_ok=True)
            with open(os.path.join(apps, "zen.desktop"), "w") as f:
                f.write("[Desktop Entry]\nName=Zen Browser\n"
                        "Exec=%s %%u\nIcon=%s\nType=Application\n"
                        "Categories=Network;WebBrowser;\n"
                        "MimeType=text/html;x-scheme-handler/http;"
                        "x-scheme-handler/https;\n"
                        % (exe, os.path.join(
                            inner, "browser/chrome/icons/default/default128.png")))
            print(json.dumps({"ok": True, "id": bid, "pacman": False}))
        except Exception as e:
            print(json.dumps({"ok": False, "id": bid,
                              "error": str(e)[:200]}))
        return
    # Firefox/Chromium: pacman no Kitty, senha digitada pelo usuário.
    script = ("echo %s; "
              "sudo pacman -S --needed %s; echo; "
              "echo %s; "
              "read -p %s"
              % (shlex.quote(tr("Instalando {name} (pacote {pkg}) — digite sua senha:").format(name=b["name"], pkg=b["pkg"])),
                 b["pkg"],
                 shlex.quote(tr("Terminou. Pode fechar e voltar pras Configurações.")),
                 shlex.quote(tr("Enter pra fechar..."))))
    try:
        subprocess.Popen(["kitty", "--title", tr("Sirius: instalar ") + b["name"],
                          "bash", "-c", script],
                         env=_session_env(), start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print(json.dumps({"ok": True, "id": bid, "pacman": True}))
    except Exception as e:
        print(json.dumps({"ok": False, "id": bid, "error": str(e)[:200]}))

def status():
    c = cfg()
    print(json.dumps({
        bid: {"installed": installed(bid), "enabled": enabled(c, bid),
              "hosts": [h for h in _manifests(bid) if os.path.exists(h)],
              "profile": _default_profile(bid)}
        for bid in BROWSERS} | {
        "daemon": os.path.exists(BIN),
        "chromiumTheme": CHROMIUM_THEME
        if os.path.isdir(CHROMIUM_THEME) else None,
        "source": c.get("themeSource", "wallpaper"),
        "mode": c.get("mode", "dark"),
    }, ensure_ascii=False))

if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "sync"
    arg = sys.argv[2] if len(sys.argv) > 2 else "firefox"
    if cmd == "sync":
        sync()
    elif cmd == "on":
        on(arg)
    elif cmd == "off":
        off(arg)
    elif cmd == "install":
        install(arg)
    elif cmd == "status":
        status()
    else:
        sys.exit(2)
