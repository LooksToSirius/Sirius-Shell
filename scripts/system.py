#!/usr/bin/env python3
# Sirius Shell - configuracoes de sistema. Tudo reversivel, com backup
# de primeira vez em ~/rice-backup/sirius-settings-20261229/.
# Le as chaves sys* de config/settings.json e regenera arquivos
# "managed" proprios, sem reescrever as configs do Rafael.
import colorsys, importlib.util, json, os, re, shutil, subprocess, sys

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
    ("it", ""), ("pt", ""),
    # Legado: jp/cn sairam da lista da UI (sem IME nao compoem kana/
    # hanzi; ver scripts/ime.py), mas quem ja tinha escolhido um
    # deles nao perde o layout de repente num update.
    ("jp", ""), ("cn", ""),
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

# ---------- borda das janelas seguindo o tema ----------
def _palette(c):
    """Paleta efetiva (wallpaper/preset/custom) da fonte unica do
    Spicetify, mais o tertiary que ela nao expoe."""
    spec = importlib.util.spec_from_file_location(
        "sirius_spicetify", os.path.join(SHELL_DIR, "scripts/spicetify.py"))
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
    mod.HOME = HOME
    mod.COLORS = os.path.join(HOME, ".local/state/sirius-shell/colors.json")
    if "themeSource" not in c:
        # Instalacao nova sem settings: padrao do Config e preset,
        # nao o fallback azul do wallpaper ausente.
        c = {**c, "themeSource": "preset"}
    pal = dict(mod.palette(c))
    mode = c.get("mode", "dark"); source = c.get("themeSource", "wallpaper")
    tertiary = None
    if source == "custom":
        tertiary = (c.get("customColors") or {}).get("accent")
    elif source == "preset":
        try:
            src = open(os.path.join(SHELL_DIR, "theme/Theme.qml")).read()
            pid = re.escape(str(c.get("themePreset", "sirius-noite")))
            m = re.search(r'\{\s*id:\s*"' + pid + r'"(.*?)(?=\n        \{ id:|\n    \])',
                          src, re.S)
            block = m.group(1) if m else ""
            if mode == "light" and "light:" in block:
                block = block[block.index("light:"):]
            t = re.search(r'\btertiary:\s*"(#[0-9a-fA-F]{6})"', block)
            tertiary = t.group(1) if t else None
        except Exception:
            tertiary = None
    else:
        try:
            colors = json.load(open(os.path.join(
                HOME, ".local/state/sirius-shell/colors.json")))["colors"]
            tertiary = (colors.get("tertiary") or {}).get(mode) \
                or (colors.get("tertiary") or {}).get("dark")
        except Exception:
            tertiary = None
    pal["tertiary"] = tertiary if _hex(tertiary) else pal.get("secondary", "#dbc58c")
    return pal

def _hex(v):
    return isinstance(v, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", v) is not None

def _rgba(hexs, alpha):
    return "rgba(%s%s)" % (hexs.lstrip("#").lower(), alpha)

def border_values(c, pal=None):
    """(size, active_lua, inactive_lua) ou None se nao gerenciar.

    Modos: tema (gradiente primary->tertiary 45deg, o angulo que o
    Rafael ja tinha; solido se gradiente desligado), fixa (cor
    escolhida solida), sem (border_size 0), sistema (None: bloco
    some do gerenciado e vale o hyprland.lua do usuario, reversivel).
    Inativa: outline do tema com alfa 66, discreta em qualquer modo.
    """
    mode = str(c.get("sysBorderMode", "tema"))
    if mode not in ("tema", "fixa", "sem"):
        return None
    try:
        size = max(0, min(4, int(c.get("sysBorderSize", 1))))
    except Exception:
        size = 1
    if mode == "sem" or size == 0:
        return (0, None, None)
    pal = pal or _palette(c)
    inactive = '"%s"' % _rgba(pal["outline"] if _hex(pal.get("outline"))
                              else "#938f99", "66")
    if mode == "fixa":
        color = c.get("sysBorderColor")
        if not _hex(color):
            color = pal["primary"] if _hex(pal.get("primary")) else "#ffb4aa"
        return (size, '"%s"' % _rgba(color, "ee"), inactive)
    primary = pal["primary"] if _hex(pal.get("primary")) else "#ffb4aa"
    if c.get("sysBorderGradient", True) is False:
        return (size, '"%s"' % _rgba(primary, "ee"), inactive)
    tertiary = pal["tertiary"] if _hex(pal.get("tertiary")) else primary
    active = ('{ colors = { "%s", "%s" }, angle = 45 }'
              % (_rgba(primary, "ee"), _rgba(tertiary, "ee")))
    return (size, active, inactive)

def border_lines(c, pal=None):
    """Linhas general/group dentro do hl.config gerenciado."""
    values = border_values(c, pal)
    tearing = str(bool(c.get("sysTearing", False))).lower()
    if values is None:
        return ["  general = { allow_tearing = %s }," % tearing]
    size, active, inactive = values
    if active is None:
        return ["  general = { allow_tearing = %s, border_size = 0 }," % tearing]
    return [
        "  general = { allow_tearing = %s, border_size = %d," % (tearing, size),
        "    col = { active_border = %s," % active,
        "            inactive_border = %s," % inactive,
        "            nogroup_border_active = %s," % active,
        "            nogroup_border = %s } }," % inactive,
        "  group = { col = { border_active = %s," % active,
        "                      border_inactive = %s } }," % inactive,
    ]

def border_eval(c, pal=None):
    """Snippet hl.config pra aplicar ao vivo via hyprctl eval.

    Garante a borda na sessao atual independente da ordem dos
    require() no hyprland.lua pessoal (que a Sirius nao edita):
    o eval roda depois do reload e o ultimo hl.config vence.
    No modo sistema devolve None: o reload sozinho restaura.
    """
    values = border_values(c, pal)
    if values is None:
        return None
    size, active, inactive = values
    if active is None:
        return "hl.config({ general = { border_size = 0 } })"
    return ("hl.config({ general = { border_size = %d, col = { "
            "active_border = %s, inactive_border = %s, "
            "nogroup_border_active = %s, nogroup_border = %s } }, "
            "group = { col = { border_active = %s, "
            "border_inactive = %s } } })"
            % (size, active, inactive, active, inactive, active, inactive))


# ---------- terminal seguindo a paleta ----------
def _rgb(hexs):
    h = hexs.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

def _mix(a, b, t):
    A, B = _rgb(a), _rgb(b)
    return "#" + "".join("%02x" % round((A[i] + (B[i] - A[i]) * t) * 255)
                         for i in range(3))

def _lum(hexs):
    r, g, b = _rgb(hexs)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def _harmonize(hexs, primary):
    """Gira o matiz da cor ANSI em direcao ao primary da paleta, com
    teto: verde continua verde e vermelho continua vermelho (diff e
    erro legiveis), mas a familia inteira conversa com o wallpaper."""
    h, l, s = colorsys.rgb_to_hls(*_rgb(hexs))
    ph = colorsys.rgb_to_hls(*_rgb(primary))[0]
    diff = (ph - h + 0.5) % 1.0 - 0.5
    cap = 18 / 360
    h = (h + max(-cap, min(cap, diff * 0.22))) % 1.0
    r, g, b = colorsys.hls_to_rgb(h, l, s)
    return "#" + "".join("%02x" % round(v * 255) for v in (r, g, b))

def kitty_colors(c, pal=None):
    """Cores do Kitty geradas da paleta efetiva (wallpaper, preset ou
    custom), no mesmo degrau de superficie dos paineis: cinza tingido
    por padrao, preto profundo quando o tom pede, claro no modo claro.
    Sem isso o terminal ficava com o tema manual antigo pra sempre,
    porque nada regenerava as cores na troca de wallpaper."""
    pal = pal or _palette(c)
    bg0, text = pal["background"], pal["text"]
    primary, secondary = pal["primary"], pal["secondary"]
    light = _lum(bg0) > 0.55
    if light:
        bg = bg0
    elif c.get("surfaceTone") == "preto-profundo":
        bg = "#030308"
    else:
        bg = _mix(bg0, "#ffffff", 0.045)
    if light:
        base = ["#d20f39", "#40a02b", "#df8e1d",
                "#1e66f5", "#8839ef", "#179299"]
    else:
        base = ["#f38ba8", "#a6da95", "#f0d48a",
                "#8aadf4", "#c6a0f6", "#8bd5ca"]
    ansi = [_harmonize(x, primary) for x in base]
    ansi[0] = pal["error"] if _hex(pal.get("error")) else ansi[0]
    bright = [_mix(x, text, 0.28 if not light else 0.12) for x in ansi]
    on_primary = bg if _lum(primary) > 0.45 else text
    colors = {
        "foreground": text, "background": bg,
        "cursor": primary, "cursor_text_color": bg,
        "selection_foreground": text,
        "selection_background": pal["surfaceVariant"],
        "url_color": primary,
        "active_border_color": primary,
        "inactive_border_color": pal["surfaceVariant"],
        "active_tab_foreground": on_primary,
        "active_tab_background": primary,
        "inactive_tab_foreground": pal["textVariant"],
        "inactive_tab_background": _mix(bg, text, 0.10),
        "tab_bar_background": bg,
        "mark1_foreground": on_primary, "mark1_background": primary,
        "mark2_foreground": bg, "mark2_background": secondary,
        "mark3_foreground": bg, "mark3_background": pal["tertiary"],
        "scrollbar_handle_color": pal["outline"],
        "scrollbar_track_color": pal["surfaceVariant"],
        "color0": _mix(bg, text, 0.20 if not light else 0.75),
        "color7": pal["textVariant"], "color8": pal["outline"],
        "color15": text,
    }
    for i, col in enumerate(ansi, 1):
        colors["color%d" % i] = col
    for i, col in enumerate(bright, 9):
        colors["color%d" % i] = col
    return {k: v.lower() for k, v in colors.items()}

def kitty_color_lines(c, pal=None):
    colors = kitty_colors(c, pal)
    order = (["foreground", "background", "cursor", "cursor_text_color",
              "selection_foreground", "selection_background", "url_color",
              "active_border_color", "inactive_border_color",
              "active_tab_foreground", "active_tab_background",
              "inactive_tab_foreground", "inactive_tab_background",
              "tab_bar_background", "mark1_foreground", "mark1_background",
              "mark2_foreground", "mark2_background", "mark3_foreground",
              "mark3_background", "scrollbar_handle_color",
              "scrollbar_track_color"]
             + ["color%d" % i for i in range(16)])
    return "".join("%s %s\n" % (k, colors[k]) for k in order)


BLUR_VARIANTS = ("kawase", "acrylic", "aurora", "drops", "fluid_jar",
                 "frost", "haze", "heat_shimmer", "prism", "ripple",
                 "water")

def blur_variant(c):
    v = c.get("sysBlurVariant", "kawase")
    return v if v in BLUR_VARIANTS else "kawase"

def clamp(v, lo, hi):
    try:
        return max(lo, min(hi, float(v)))
    except (TypeError, ValueError):
        return lo


def daw_plugin_lines():
    """Janela de plugin da DAW nasce floating, nao tiling.

    O Waveform (JUCE/XWayland) abre o editor de cada plugin numa
    janela propria com a mesma class da janela principal
    ("Waveform"); o que muda e o titulo inicial: o da principal e
    "Waveform PRO" (antes, "Start-up Screen"), o do plugin e o
    nome do plugin. Regra estatica nao tem "exceto", entao a
    ordem resolve: float pra toda janela Waveform primeiro, tile
    depois so pra principal pelo titulo inicial. Dialogos da DAW
    (configuracoes, exportar) flutuam junto, que e o esperado.
    persistent_size lembra o tamanho de cada plugin pelo titulo.
    """
    return [
        "-- Sirius: plugin da DAW floating, janela principal tiling",
        'hl.window_rule({ name = "sirius-daw-plugin-float",',
        '  match = { class = "^Waveform$" },',
        "  float = true, persistent_size = true })",
        'hl.window_rule({ name = "sirius-daw-main-tile",',
        '  match = { class = "^Waveform$",',
        '            initial_title = "^(Waveform PRO|Start-up Screen)$" },',
        "  tile = true })",
    ]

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
             f"      size = {max(1, min(20, int(c.get('sysBlurSize', 2))))},",
             f"      passes = {max(1, min(10, int(c.get('sysBlurPasses', 2))))},",
             f'      variant = "{blur_variant(c)}",',
             f"      noise = {clamp(c.get('sysBlurNoise', 0.0117), 0, 1)},",
             f"      contrast = {clamp(c.get('sysBlurContrast', 0.8916), 0, 2)},",
             f"      brightness = {clamp(c.get('sysBlurBrightness', 1.0), 0, 2)},",
             f"      vibrancy = {clamp(c.get('sysBlurVibrancy', 0.1696), 0, 1)},",
             f"      vibrancy_darkness = {clamp(c.get('sysBlurVibrancyDarkness', 0), 0, 1)},",
             f"      xray = {str(bool(c.get('sysBlurXray', False))).lower()},",
             f"      popups = {str(bool(c.get('sysBlurPopups', False))).lower()},",
             f"      special = {str(bool(c.get('sysBlurSpecial', False))).lower()},",
             f"      proportional = {str(bool(c.get('sysBlurProportional', False))).lower()},",
             "    },",
             f"    shadow = {{ enabled = {str(bool(c.get('sysShadows', True))).lower()} }},",
             "  },",
             f"  animations = {{ enabled = {str(bool(c.get('sysHyprAnimations', True))).lower()} }},",
             # proportional exige o blend por shader; emite sempre
             # pra desligar de verdade ao voltar o toggle.
             f"  render = {{ use_shader_blur_blend = {str(bool(c.get('sysBlurProportional', False))).lower()} }},",
             ] + border_lines(c) + keyboard_input_lines(c) + ["})",
             # Limiar de alfa da regra de blur das superficies da
             # shell (namespace sirius:*; siriusnoblur:* fica fora).
             # Requerido depois da regra pessoal, vence no campo.
             "hl.layer_rule({",
             '  name = "sirius-blur",',
             '  match = { namespace = "^sirius:.*$" },',
             f"  ignore_alpha = {clamp(c.get('sysBlurIgnoreAlpha', 0.3), 0, 1)},",
             "  blur = true,",
             "})"] + daw_plugin_lines()
    for cls, val in (c.get("sysAppOpacity") or {}).items():
        if float(val) < 0.999:
            lines.append('hl.window_rule({ name = "sirius-opacity-%s", '
                         'match = { class = "^%s$" }, opacity = "%s %s" })'
                         % (re.sub(r"\W", "-", cls), re.escape(cls), val, val))
    os.makedirs(HYPR_DIR, exist_ok=True)
    open(managed, "w").write("\n".join(lines) + "\n")
    wr = os.path.join(HYPR_DIR, "windowrules.lua")
    txt = open(wr).read() if os.path.exists(wr) else ""
    if "sirius-managed" not in txt:
        open(wr, "a").write('\n-- Sirius Shell: configuracoes de sistema\nrequire("sirius-managed")\n')
    try:
        print(run("hyprctl", "reload").stdout.strip())
        # Borda ao vivo por cima do reload: vence qualquer ordem de
        # require no hyprland.lua pessoal sem editar o arquivo dele.
        snippet = border_eval(c)
        if snippet:
            run("hyprctl", "eval", snippet)
    except Exception:
        print("hyprctl indisponivel; gerenciado so persistido")

def _signal_kitty():
    """SIGUSR1 so se houver Kitty vivo, lendo /proc (sem pkill)."""
    import signal
    sent = False
    try:
        for pid in os.listdir("/proc"):
            if not pid.isdigit():
                continue
            try:
                with open("/proc/%s/comm" % pid) as fh:
                    if fh.read().strip() != "kitty":
                        continue
                os.kill(int(pid), signal.SIGUSR1)
                sent = True
            except Exception:
                continue
    except Exception:
        pass
    return sent

def apply_border_live(c=None, pal=None):
    """Borda nova na sessao via hyprctl eval, sem hyprctl reload.

    Troca de tema so muda cor de borda: reload inteiro do Hyprland
    (blur, regras, binds) a cada troca era o travamento percebido
    no menu. O arquivo gerenciado continua sendo atualizado pelo
    apply_hypr (blur/teclado/etc. regeneram a borda da paleta
    atual) e a sincronizacao de tema roda na subida da shell, entao
    login/reload manual tambem terminam com a borda certa.
    """
    c = cfg() if c is None else c
    snippet = border_eval(c, pal)
    if not snippet:
        return False
    run("hyprctl", "eval", snippet)
    return True

def apply_kitty(c=None, pal=None):
    c = cfg() if c is None else c
    managed = os.path.join(KITTY_DIR, "sirius-managed.conf")
    conf = os.path.join(KITTY_DIR, "kitty.conf")
    backup(conf); backup(managed)
    shell = c.get("sysTermShell", "/usr/bin/zsh")
    if not os.path.exists(shell): shell = "/usr/bin/zsh"
    # Tema baixado pela Sirius (scripts/terminal.py) entra como include
    # antes das opcoes: cor do tema, comportamento daqui.
    theme = c.get("sysTermTheme", "atual")
    theme_line = ""
    color_lines = ""
    if theme == "sirius":
        # Cores geradas da paleta, depois de qualquer include manual
        # do kitty.conf: o gerenciado e a ultima palavra.
        color_lines = kitty_color_lines(c, pal)
    elif theme and theme != "atual" and "/" not in theme and \
            os.path.exists(os.path.join(KITTY_DIR, "themes/sirius", theme)):
        theme_line = f"include themes/sirius/{theme}\n"
    tab = c.get("sysTermTabBar", "hidden")
    if tab not in ("hidden", "powerline", "slant", "fade", "separator"):
        tab = "hidden"
    lines = ("# Gerado pela Sirius Shell. Nao editar a mao.\n"
        + theme_line + color_lines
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
        + "copy_on_select %s\n" % ("yes" if c.get("sysTermCopySelect", False) else "no")
        # Splits, abas e miudezas que fazem o terminal parecer pronto:
        # barra de abas so aparece da segunda aba em diante, split com
        # borda fina, URL sublinhada ondulada, mouse some ao digitar.
        + "tab_bar_min_tabs 2\n"
        "tab_powerline_style slanted\n"
        "tab_title_template \"{bell_symbol}{activity_symbol}{index}: {title}\"\n"
        "draw_minimal_borders yes\n"
        "window_border_width 1\n"
        "mouse_hide_wait 2.0\n"
        "url_style curly\n"
        "strip_trailing_spaces smart\n"
        "map ctrl+shift+backslash launch --location=vsplit --cwd=current\n"
        "map ctrl+shift+minus launch --location=hsplit --cwd=current\n"
        "map ctrl+shift+z toggle_layout stack\n"
        "map alt+left neighboring_window left\n"
        "map alt+right neighboring_window right\n"
        "map alt+up neighboring_window up\n"
        "map alt+down neighboring_window down\n"
        "map ctrl+shift+t new_tab_with_cwd\n"
        "map ctrl+shift+enter new_window_with_cwd\n")
    if int(c.get("sysTermLineHeight", 100)) != 100:
        lines += "modify_font cell_height %d%%\n" % int(c["sysTermLineHeight"])
    # Sem mudanca de conteudo nao escreve nem sinaliza: troca de
    # tema com a mesma paleta nao acorda o terminal a toa.
    try:
        changed = open(managed).read() != lines
    except Exception:
        changed = True
    if changed:
        open(managed, "w").write(lines)
    txt = open(conf).read() if os.path.exists(conf) else ""
    if "sirius-managed" not in txt:
        open(conf, "a").write("\n# Sirius Shell: configuracoes de terminal\ninclude sirius-managed.conf\n")
        changed = True
    if changed:
        _signal_kitty()
    print("kitty ok")
    return changed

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
