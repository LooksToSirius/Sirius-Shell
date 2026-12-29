#!/usr/bin/env python3
# Sirius Shell - configuracoes de sistema. Tudo reversivel, com backup
# de primeira vez em ~/rice-backup/sirius-settings-20261229/.
# Le as chaves sys* de config/settings.json e regenera arquivos
# "managed" proprios, sem reescrever as configs do Rafael.
import json, os, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config/settings.json")
BACKUP = os.path.join(HOME, "rice-backup/sirius-settings-20261229")

def _config_dir(env, dotfiles_rel, xdg_rel):
    """Diretorio de config sem caminho fixo da maquina do autor:
    env explicita > ~/.dotfiles/<rel> se existir > XDG_CONFIG_HOME."""
    if os.environ.get(env):
        return os.path.expanduser(os.environ[env])
    dot = os.path.join(HOME, ".dotfiles", dotfiles_rel)
    if os.path.isdir(dot):
        return dot
    xdg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    return os.path.join(xdg, xdg_rel)
def _zshrc():
    if os.environ.get("SIRIUS_ZSHRC"):
        return os.path.expanduser(os.environ["SIRIUS_ZSHRC"])
    dot = os.path.join(HOME, ".dotfiles/zsh/.zshrc")
    return dot if os.path.exists(dot) else os.path.join(HOME, ".zshrc")
HYPR_DIR = _config_dir("SIRIUS_HYPR_DIR", "hypr", "hypr")
KITTY_DIR = _config_dir("SIRIUS_KITTY_DIR", "kitty", "kitty")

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
    hypr = os.path.join(env["XDG_RUNTIME_DIR"], "hypr")
    if os.path.isdir(hypr) and os.listdir(hypr):
        env.setdefault("HYPRLAND_INSTANCE_SIGNATURE", sorted(os.listdir(hypr))[0])
    return subprocess.run(args, capture_output=True, text=True, env=env)

KEYBOARD_LAYOUTS = {
    ("br", "abnt2"), ("br", ""), ("us", ""), ("us", "intl"),
    ("gb", ""), ("es", ""), ("latam", ""), ("fr", ""), ("de", ""),
    ("jp", ""), ("cn", ""), ("pt", ""),
}
KEYBOARD_SWITCH = {
    "alt_shift": "grp:alt_shift_toggle",
    "ctrl_shift": "grp:ctrl_shift_toggle",
    "win_space": "grp:win_space_toggle",
    "shifts": "grp:shifts_toggle",
}
KEYBOARD_CAPS = {
    "escape": "caps:escape", "ctrl": "caps:ctrl_modifier",
    "super": "caps:super", "backspace": "caps:backspace",
    "none": "caps:none",
}
KEYBOARD_COMPOSE = {
    "ralt": "compose:ralt", "menu": "compose:menu",
    "rctrl": "compose:rctrl",
}

def keyboard_input_lines(c):
    """Bloco input do Hyprland, so com o que o usuario escolheu.

    Sem escolha explicita ("sistema"/-1/"padrao") a linha nao entra:
    vale o hyprland.lua dele. Restaurar = bloco some, reversivel.
    Valores fora da allowlist sao ignorados (settings.json nao injeta Lua).
    """
    fields = []
    primary = (str(c.get("sysKeyboardLayout", "sistema")),
               str(c.get("sysKeyboardVariant", "")))
    options = []
    if primary in KEYBOARD_LAYOUTS:
        layouts = [primary[0]]; variants = [primary[1]]
        secondary = str(c.get("sysKeyboardSecondary", ""))
        if ":" in secondary:
            sec = tuple(secondary.split(":", 1))
            if sec in KEYBOARD_LAYOUTS and sec != primary:
                layouts.append(sec[0]); variants.append(sec[1])
                switch = KEYBOARD_SWITCH.get(str(c.get("sysKeyboardSwitch", "")))
                if switch: options.append(switch)
        fields.append(f'    kb_layout = "{",".join(layouts)}",')
        fields.append(f'    kb_variant = "{",".join(variants)}",')
    caps = KEYBOARD_CAPS.get(str(c.get("sysKeyboardCaps", "padrao")))
    if caps: options.append(caps)
    compose = KEYBOARD_COMPOSE.get(str(c.get("sysKeyboardCompose", "padrao")))
    if compose: options.append(compose)
    if options:
        fields.append(f'    kb_options = "{",".join(options)}",')
    try:
        rate = int(c.get("sysKeyboardRepeatRate", -1))
    except Exception:
        rate = -1
    if rate >= 0:
        fields.append(f"    repeat_rate = {max(0, min(100, rate))},")
    try:
        delay = int(c.get("sysKeyboardRepeatDelay", -1))
    except Exception:
        delay = -1
    if delay >= 0:
        fields.append(f"    repeat_delay = {max(0, min(2000, delay))},")
    numlock = str(c.get("sysKeyboardNumlock", "sistema"))
    if numlock in ("ligado", "desligado"):
        fields.append("    numlock_by_default = %s,"
                      % str(numlock == "ligado").lower())
    resolve = str(c.get("sysKeyboardResolveBinds", "sistema"))
    if resolve in ("ligado", "desligado"):
        fields.append("    resolve_binds_by_sym = %s,"
                      % str(resolve == "ligado").lower())
    if not fields:
        return []
    return ["  input = {"] + fields + ["  },"]

def apply_hypr():
    c = cfg()
    managed = os.path.join(HYPR_DIR, "sirius-managed.lua")
    backup(os.path.join(HYPR_DIR, "windowrules.lua")); backup(managed)
    lines = ["-- Gerado pela Sirius Shell (Configuracoes). Nao editar a mao.",
             "hl.config({",
             "  decoration = {",
             f"    active_opacity = {float(c.get('sysAppsOpacity', 1.0))},",
             f"    inactive_opacity = {float(c.get('sysAppsOpacityInactive', 1.0))},",
             "    blur = {",
             f"      enabled = {str(bool(c.get('sysBlurEnabled', True))).lower()},",
             f"      size = {int(c.get('sysBlurSize', 2))},",
             f"      passes = {int(c.get('sysBlurPasses', 2))},",
             "    },",
             f"    shadow = {{ enabled = {str(bool(c.get('sysShadows', True))).lower()} }},",
             "  },",
             f"  animations = {{ enabled = {str(bool(c.get('sysHyprAnimations', True))).lower()} }},",
             f"  general = {{ allow_tearing = {str(bool(c.get('sysTearing', False))).lower()} }},",
             ] + keyboard_input_lines(c) + ["})"]
    for cls, val in (c.get("sysAppOpacity") or {}).items():
        if float(val) < 0.999:
            lines.append('hl.window_rule({ name = "sirius-opacity-%s", '
                         'match = { class = "^%s$" }, opacity = "%s %s" })'
                         % (re.sub(r"\W", "-", cls), re.escape(cls), val, val))
    open(managed, "w").write("\n".join(lines) + "\n")
    wr = os.path.join(HYPR_DIR, "windowrules.lua")
    txt = open(wr).read()
    if "sirius-managed" not in txt:
        open(wr, "a").write('\n-- Sirius Shell: configuracoes de sistema\nrequire("sirius-managed")\n')
    print(run("hyprctl", "reload").stdout.strip())

def apply_kitty():
    c = cfg()
    managed = os.path.join(KITTY_DIR, "sirius-managed.conf")
    conf = os.path.join(KITTY_DIR, "kitty.conf")
    backup(conf); backup(managed)
    shell = c.get("sysTermShell", "/usr/bin/zsh")
    if not os.path.exists(shell): shell = "/usr/bin/zsh"
    # Tema baixado pela Sirius (scripts/terminal.py) entra como include
    # antes das opcoes: cor do tema, comportamento daqui.
    theme = c.get("sysTermTheme", "atual")
    theme_line = ""
    if theme and theme != "atual" and "/" not in theme and \
            os.path.exists(os.path.join(KITTY_DIR, "themes/sirius", theme)):
        theme_line = f"include themes/sirius/{theme}\n"
    tab = c.get("sysTermTabBar", "hidden")
    if tab not in ("hidden", "powerline", "slant", "fade", "separator"):
        tab = "hidden"
    lines = ("# Gerado pela Sirius Shell. Nao editar a mao.\n"
        + theme_line
        + f"shell {shell}\n"
        f"font_family {c.get('sysTermFont', 'JetBrainsMono Nerd Font Mono')}\n"
        f"font_size {float(c.get('sysTermFontSize', 12))}\n"
        f"background_opacity {float(c.get('sysTermOpacity', 0.35))}\n"
        f"background_blur {int(c.get('sysTermBlur', 0))}\n"
        f"cursor_shape {c.get('sysTermCursor', 'block')}\n"
        f"window_padding_width {int(c.get('sysTermPadding', 0))}\n"
        "disable_ligatures %s\n" % ("never" if c.get("sysTermLigatures", True) else "always")
        + f"cursor_trail {int(c.get('sysTermCursorTrail', 3))}\n"
        "cursor_blink_interval %s\n" % ("0.5" if c.get("sysTermCursorBlink", True) else "0")
        + f"tab_bar_style {tab}\n"
        "hide_window_decorations %s\n" % ("yes" if c.get("sysTermDecorations", False) else "no")
        + f"scrollback_lines {int(c.get('sysTermScrollback', 2000))}\n"
        "enable_audio_bell %s\n" % ("yes" if c.get("sysTermBell", False) else "no")
        + "copy_on_select %s\n" % ("yes" if c.get("sysTermCopySelect", False) else "no"))
    if int(c.get("sysTermLineHeight", 100)) != 100:
        lines += "modify_font cell_height %d%%\n" % int(c["sysTermLineHeight"])
    open(managed, "w").write(lines)
    txt = open(conf).read()
    if "sirius-managed" not in txt:
        open(conf, "a").write("\n# Sirius Shell: configuracoes de terminal\ninclude sirius-managed.conf\n")
    run("pkill", "-USR1", "kitty")
    print("kitty ok")

PLUGINS = {
    "autosuggestions": "zinit light zsh-users/zsh-autosuggestions",
    "syntax-highlighting": "zinit light zsh-users/zsh-syntax-highlighting",
    "starship": 'eval "$(starship init zsh)"',
    "fzf": "source <(fzf --zsh",
}
def zsh_plugin(name, on):
    path = _zshrc(); backup(path)
    needle = PLUGINS[name]; out = []
    for line in open(path).read().splitlines():
        stripped = line.replace("# sirius-off: ", "")
        if needle in stripped:
            line = stripped if on else "# sirius-off: " + stripped
        out.append(line)
    open(path, "w").write("\n".join(out) + "\n"); print(name, on)

def gtk(kind, value):
    keys = {"gtk": "gtk-theme", "icons": "icon-theme", "cursor": "cursor-theme",
            "font": "font-name", "mono": "monospace-font-name"}
    run("gsettings", "set", "org.gnome.desktop.interface", keys[kind], value)
    if kind == "cursor": run("hyprctl", "setcursor", value, "24")
    print(kind, value)

MIME = {"browser": ["text/html", "x-scheme-handler/http", "x-scheme-handler/https"],
        "files": ["inode/directory"], "editor": ["text/plain"],
        "player": ["audio/mpeg", "audio/x-wav", "video/mp4"],
        "image": ["image/png", "image/jpeg"]}
def default_app(kind, desktop):
    for m in MIME.get(kind, []): run("xdg-mime", "default", desktop, m)
    if kind == "browser": run("xdg-settings", "set", "default-web-browser", desktop)
    print(kind, desktop)

def spicetify(scheme):
    conf = os.path.join(HOME, ".config/spicetify/config-xpui.ini"); backup(conf)
    txt = re.sub(r"(?m)^color_scheme\s*=.*$", f"color_scheme           = {scheme}", open(conf).read())
    open(conf, "w").write(txt)
    print(run("spicetify", "apply", "-n").stdout[-200:])

def firefox_dynamic(on, bid="firefox"):
    # Tema da Sirius nos navegadores (scripts/pywalfox.py): Firefox/Zen via
    # pywalfox, Chromium via tema gerado. on restaura/instala e sincroniza
    # a paleta da shell; off move pra .sirius-off.
    print(run("python3", os.path.join(SHELL_DIR, "scripts/pywalfox.py"),
              "on" if on else "off", bid).stdout[-300:])

def browser_install(bid):
    print(run("python3", os.path.join(SHELL_DIR, "scripts/pywalfox.py"),
              "install", bid).stdout[-300:])

def pipewire(rate, quantum):
    d = os.path.join(HOME, ".config/pipewire/pipewire.conf.d"); os.makedirs(d, exist_ok=True)
    f = os.path.join(d, "99-sirius.conf"); backup(f)
    open(f, "w").write("# Gerado pela Sirius Shell\ncontext.properties = {\n"
                       f"    default.clock.rate = {int(rate)}\n"
                       f"    default.clock.quantum = {int(quantum)}\n}}\n")
    run("pw-metadata", "-n", "settings", "0", "clock.force-quantum", str(int(quantum)))
    print("pipewire", rate, quantum, "(rate vale no proximo login do PipeWire)")

def detect_monitor_output():
    """Saida real do monitor: env explicita > settings > hyprctl.

    Sem Hyprland respondendo, cai para HDMI-A-1 (comportamento antigo)
    em vez de quebrar; o nome e validado para nao injetar Lua.
    """
    for candidate in (os.environ.get("SIRIUS_MONITOR_OUTPUT"),
                      cfg().get("sysMonitorOutput")):
        if candidate and re.fullmatch(r"[A-Za-z0-9._-]+", str(candidate)):
            return str(candidate)
    try:
        monitors = json.loads(run("hyprctl", "monitors", "-j").stdout or "[]")
    except Exception:
        monitors = []  # sem hyprctl/sessao: fallback abaixo
    names = [m.get("name") for m in monitors
             if isinstance(m, dict) and m.get("name")
             and re.fullmatch(r"[A-Za-z0-9._-]+", str(m["name"]))]
    focused = [m["name"] for m in monitors
               if isinstance(m, dict) and m.get("focused")
               and m.get("name") in names]
    if focused:
        return focused[0]
    if names:
        return names[0]
    return "HDMI-A-1"

def monitor(mode, scale, transform):
    # Valores validados: settings/UI nao injetam Lua arbitrario.
    if not re.fullmatch(r"(\d+x\d+@[\d.]+|preferred|highres|highrr)",
                        str(mode)):
        mode = "preferred"
    try:
        scale = float(scale)
    except Exception:
        scale = 1.0
    scale = max(0.5, min(3.0, scale))
    try:
        transform = int(transform)
    except Exception:
        transform = 0
    transform = transform if 0 <= transform <= 7 else 0
    output = detect_monitor_output()
    lua = ('hl.monitor({ output = "%s", mode = "%s", position = "0x0", '
           'scale = %s, transform = %d })' % (output, mode, scale, transform))
    # Persiste entre reboots pelo caminho gerenciado existente: arquivo
    # proprio requerido pelo windowrules.lua, igual ao sirius-managed.
    managed = os.path.join(HYPR_DIR, "sirius-monitor.lua")
    backup(managed)
    os.makedirs(HYPR_DIR, exist_ok=True)
    open(managed, "w").write(
        "-- Gerado pela Sirius Shell (Configuracoes > Tela). Nao editar a mao.\n"
        + lua + "\n")
    wr = os.path.join(HYPR_DIR, "windowrules.lua")
    if os.path.exists(wr):
        txt = open(wr).read()
        if "sirius-monitor" not in txt:
            backup(wr)
            open(wr, "a").write(
                '\n-- Sirius Shell: monitor persistido\n'
                'require("sirius-monitor")\n')
    try:
        print(run("hyprctl", "eval", lua).stdout.strip())
    except Exception:
        print("hyprctl indisponivel; monitor so persistido")
    print("monitor", output, mode, scale, transform)

def nightlight(on, temp):
    run("pkill", "hyprsunset")
    if on:
        subprocess.Popen(["hyprsunset", "-t", str(int(temp))],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True,
                         env={**os.environ, "XDG_RUNTIME_DIR": f"/run/user/{os.getuid()}",
                              "WAYLAND_DISPLAY": "wayland-1"})
    print("nightlight", on, temp)

def nvim_transparent(on):
    d = os.path.join(HOME, ".config/nvim/lua"); f = os.path.join(d, "sirius-managed.lua")
    backup(f)
    open(f, "w").write("-- Gerado pela Sirius Shell\n"
                       + ("vim.api.nvim_set_hl(0, 'Normal', { bg = 'none' })\n"
                          "vim.api.nvim_set_hl(0, 'NormalFloat', { bg = 'none' })\n" if on else ""))
    init = os.path.join(HOME, ".config/nvim/init.lua"); backup(init)
    txt = open(init).read()
    if "sirius-managed" not in txt:
        open(init, "a").write('\npcall(require, "sirius-managed")\n')
    print("nvim transparent", on)

def info():
    def out(*a):
        try: return run(*a).stdout.strip()
        except Exception: return ""
    clients = []
    try:
        clients = sorted({c["class"] for c in json.loads(out("hyprctl", "clients", "-j") or "[]")})
    except Exception: pass
    print(json.dumps({
        "openApps": clients,
        "gitName": out("git", "config", "--global", "user.name"),
        "gitEmail": out("git", "config", "--global", "user.email"),
        "zram": out("zramctl", "--noheadings", "--output", "DISKSIZE,DATA,COMPR"),
        "mem": out("free", "-h").splitlines()[1] if out("free", "-h") else "",
        "governor": open("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor").read().strip()
                    if os.path.exists("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor") else "",
        "defaults": {k: out("xdg-mime", "query", "default", v[0]) for k, v in MIME.items()},
        "pluginPaths": [p for p in ["~/.vst3", "~/.lv2", "~/.clap", "~/Músicas/Plugins"]
                        if os.path.isdir(os.path.expanduser(p))],
        "sink": out("pactl", "get-default-sink"),
        "monitorOutput": detect_monitor_output(),
        "browsers": {bid: any(shutil.which(b) or os.path.exists(
            os.path.join(HOME, ".local/bin", b)) for b in bins)
            for bid, bins in {"firefox": ["firefox"],
                              "zen": ["zen-browser", "zen"],
                              "chromium": ["chromium", "chromium-browser"]
                              }.items()},
    }, ensure_ascii=False))

if __name__ == "__main__":
    a = sys.argv[1:]
    if not a: sys.exit(2)
    cmd, rest = a[0], a[1:]
    {"apply-hypr": apply_hypr, "apply-kitty": apply_kitty, "info": info,
     "zsh-plugin": lambda: zsh_plugin(rest[0], rest[1] == "on"),
     "gtk": lambda: gtk(rest[0], rest[1]),
     "default-app": lambda: default_app(rest[0], rest[1]),
     "spicetify": lambda: spicetify(rest[0]),
     "spicetify-theme": lambda: print(run("python3", os.path.join(SHELL_DIR, "scripts/spicetify.py"), "apply").stdout[-500:]),
     "firefox-dynamic": lambda: firefox_dynamic(rest[0] == "on"),
     "browser-theme": lambda: firefox_dynamic(rest[1] == "on", rest[0]),
     "browser-install": lambda: browser_install(rest[0]),
     "pipewire": lambda: pipewire(rest[0], rest[1]),
     "monitor": lambda: monitor(rest[0], rest[1], rest[2]),
     "nightlight": lambda: nightlight(rest[0] == "on", rest[1]),
     "nvim-transparent": lambda: nvim_transparent(rest[0] == "on"),
     }[cmd]()
