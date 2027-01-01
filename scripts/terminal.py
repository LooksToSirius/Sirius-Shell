#!/usr/bin/env python3
"""Catalogos de terminal da Sirius: temas Kitty, presets Starship,
plugins zsh/fish e shells baixaveis.

Uso:
  terminal.py catalog            -> JSON {themes, presets, zshPlugins,
                                           fishPlugins, shells}
  terminal.py theme-install ID   -> baixa tema de kovidgoyal/kitty-themes
                                    pra ~/.dotfiles/kitty/themes/sirius/
  terminal.py theme-remove ID    -> remove o tema baixado pela Sirius
  terminal.py starship-apply ID  -> aplica preset (original guardado em
                                    starship.toml.sirius-original)
  terminal.py zsh-plugin ID on|off
                                 -> baixa (git clone zinit) e liga/desliga
                                    no bloco gerenciado do .zshrc
  terminal.py fish-plugin ID on|off
                                 -> baixa conf.d pra ~/.config/fish/conf.d
                                    (sirius-<id>.fish; off = .fish.off)
  terminal.py shell-install ID   -> baixa binario pra ~/.local/bin (nushell)
Tudo reversivel e sem sudo. Quem escreve o sirius-managed.conf do Kitty
continua sendo system.py apply-kitty (tema entra como include la).
"""
import concurrent.futures
import importlib.util
import io
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import urllib.request

import os as _os, sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from sirius_i18n import tr

HOME = os.path.expanduser("~")
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config/settings.json")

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
KITTY_THEMES = os.path.join(_config_dir("SIRIUS_KITTY_DIR", "kitty", "kitty"), "themes/sirius")
CACHE = os.path.join(HOME, ".cache/sirius-shell/term-theme-palettes.json")
UA = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) SiriusShell/1.0"}
THEME_RAW = ("https://raw.githubusercontent.com/kovidgoyal/"
             "kitty-themes/master/themes/")

# (id, nome, arquivo no kitty-themes, descricao pt-BR)
THEMES = [
    ("catppuccin-mocha", "Catppuccin Mocha", "Catppuccin-Mocha.conf",
     "Pastel escuro, o queridinho do rice"),
    ("catppuccin-macchiato", "Catppuccin Macchiato",
     "Catppuccin-Macchiato.conf", "Pastel escuro um tom acima do Mocha"),
    ("catppuccin-frappe", "Catppuccin Frappé", "Catppuccin-Frappe.conf",
     "Pastel escuro mais suave"),
    ("catppuccin-latte", "Catppuccin Latte", "Catppuccin-Latte.conf",
     "Pastel claro"),
    ("tokyo-night", "Tokyo Night", "tokyo_night_night.conf",
     "Azul noturno de Tóquio"),
    ("tokyo-night-storm", "Tokyo Night Storm", "tokyo_night_storm.conf",
     "Tokyo Night mais contrastado"),
    ("tokyo-night-moon", "Tokyo Night Moon", "tokyo_night_moon.conf",
     "Tokyo Night arroxeado"),
    ("tokyo-night-day", "Tokyo Night Day", "tokyo_night_day.conf",
     "Tokyo Night claro"),
    ("gruvbox-dark", "Gruvbox Dark", "gruvbox-dark.conf",
     "Retrô quente, marrom e laranja"),
    ("gruvbox-light", "Gruvbox Light", "gruvbox-light.conf",
     "Gruvbox claro"),
    ("nord", "Nord", "Nord.conf", "Azul gelo ártico"),
    ("rose-pine", "Rosé Pine", "rose-pine.conf",
     "Rosa e pinho, elegante"),
    ("rose-pine-moon", "Rosé Pine Moon", "rose-pine-moon.conf",
     "Rosé Pine mais azulado"),
    ("rose-pine-dawn", "Rosé Pine Dawn", "rose-pine-dawn.conf",
     "Rosé Pine claro"),
    ("dracula", "Dracula", "Dracula.conf", "Roxo e rosa clássicos"),
    ("one-dark", "One Dark", "OneDark.conf", "O tema do Atom"),
    ("kanagawa", "Kanagawa", "kanagawa.conf",
     "Inspirado na onda de Hokusai"),
    ("kanagawa-dragon", "Kanagawa Dragon", "kanagawa_dragon.conf",
     "Kanagawa mais escuro e cinza"),
    ("everforest", "Everforest", "everforest_dark_medium.conf",
     "Verde floresta confortável"),
    ("ayu", "Ayu Dark", "ayu.conf", "Escuro com laranja vivo"),
    ("ayu-mirage", "Ayu Mirage", "ayu_mirage.conf", "Ayu azulado"),
    ("solarized-dark", "Solarized Dark", "Solarized_Dark.conf",
     "O clássico de precisão de cor"),
    ("solarized-light", "Solarized Light", "Solarized_Light.conf",
     "Solarized claro"),
    ("nightfox", "Nightfox", "Nightfox.conf", "Azul noite suave"),
    ("monokai", "Monokai", "Monokai.conf", "O clássico do Sublime"),
    ("github-dark", "GitHub Dark", "GitHub_Dark.conf",
     "Igual ao GitHub no escuro"),
    ("synthwave", "SynthWave '84", "SynthWave84_Python.conf",
     "Neon anos 80"),
    ("vesper", "Vesper", "Vesper.conf", "Escuro minimalista quente"),
    ("moonlight", "Moonlight", "moonlight.conf", "Luar azulado"),
]

# (id do starship, nome, descricao) — id "original" restaura o dele
PRESETS = [
    ("original", "Meu prompt atual", "O starship.toml que já estava aqui"),
    ("nerd-font-symbols", "Nerd Font Symbols",
     "Ícones Nerd Font em tudo"),
    ("pure-preset", "Pure", "Minimalista estilo Pure"),
    ("pastel-powerline", "Pastel Powerline", "Powerline pastel segmentado"),
    ("catppuccin-powerline", "Catppuccin Powerline",
     "Powerline nas cores Catppuccin"),
    ("tokyo-night", "Tokyo Night", "Powerline Tokyo Night"),
    ("gruvbox-rainbow", "Gruvbox Rainbow", "Powerline Gruvbox"),
    ("jetpack", "Jetpack", "Completo, estilo Spaceship"),
    ("bracketed-segments", "Bracketed Segments", "Segmentos entre colchetes"),
    ("plain-text-symbols", "Plain Text Symbols", "Sem ícones, só texto"),
    ("no-nerd-font", "No Nerd Font", "Emoji em vez de Nerd Font"),
    ("no-runtime-versions", "No Runtime Versions",
     "Esconde versões de linguagens"),
    ("no-empty-icons", "No Empty Icons", "Sem ícone vazio de linguagem"),
]

# (id, nome, repo zinit ou None, linhas extras, descricao)
ZSH_PLUGINS = [
    ("completions", "zsh-completions", "zsh-users/zsh-completions", [],
     "Completações pra centenas de comandos"),
    ("history-substring", "history-substring-search",
     "zsh-users/zsh-history-substring-search",
     ["bindkey '^[[A' history-substring-search-up",
      "bindkey '^[[B' history-substring-search-down"],
     "Seta pra cima busca no histórico pelo que já digitou"),
    ("fzf-tab", "fzf-tab", "Aloxaf/fzf-tab", [],
     "Tab vira busca fuzzy com prévia"),
    ("autopair", "zsh-autopair", "hlissner/zsh-autopair",
     ["autopair-init"], "Fecha aspas e parênteses sozinho"),
    ("you-should-use", "you-should-use",
     "MichaelAquilina/zsh-you-should-use", [],
     "Lembra dos aliases que você já tem"),
    ("zsh-z", "zsh-z", "agkozak/zsh-z", [],
     "Pula pra pastas frequentes com z"),
    ("forgit", "forgit", "wfxr/forgit", [],
     "Git interativo com fzf (ga, glo, gd…)"),
    ("zsh-bat", "zsh-bat", "fdellwing/zsh-bat", [],
     "cat e less com syntax highlight do bat"),
    ("colored-man", "colored-man-pages", "OMZP::colored-man-pages", [],
     "Páginas man coloridas"),
    ("sudo-esc", "sudo (Esc Esc)", "OMZP::sudo", [],
     "Esc Esc repete o comando com sudo"),
    ("zoxide", "zoxide", None,
     ["_sirius_init_cache zoxide zoxide init zsh"],
     "cd inteligente que aprende suas pastas"),
    ("atuin", "atuin", None,
     ["_sirius_init_cache atuin atuin init zsh",
      # Autosuggest pelo historico local: a estrategia do atuin spawna
      # `atuin search` a cada tecla (~45ms medidos na lata do autor).
      # Ctrl+R continua sendo do atuin.
      "ZSH_AUTOSUGGEST_STRATEGY=(history completion)"],
     "Histórico pesquisável com Ctrl+R"),
    ("eza", "eza (ls com ícones)", None,
     ["alias ls='eza --icons=auto --group-directories-first'",
      "alias ll='eza -la --icons=auto --group-directories-first'"],
     "ls moderno com ícones e cores"),
]

# (id, nome, url do conf.d, descricao)
FISH_PLUGINS = [
    ("autopair", "autopair.fish",
     "https://raw.githubusercontent.com/jorgebucaran/autopair.fish"
     "/main/conf.d/autopair.fish",
     "Fecha aspas e parênteses sozinho"),
    ("pisces", "pisces",
     "https://raw.githubusercontent.com/laughedelic/pisces"
     "/master/conf.d/pisces.fish",
     "Fecha pares automaticamente (alternativa ao autopair)"),
    ("done", "done",
     "https://raw.githubusercontent.com/franciscolourenco/done"
     "/master/conf.d/done.fish",
     "Notifica quando comando longo termina"),
    ("sponge", "sponge",
     "https://raw.githubusercontent.com/meaningful-ooo/sponge"
     "/main/conf.d/sponge.fish",
     "Limpa comandos que falharam do histórico"),
]

SHELLS = [
    ("zsh", "zsh", "/usr/bin/zsh", "O atual, com zinit e Starship"),
    ("fish", "fish", "/usr/bin/fish", "Amigável, sugestões embutidas"),
    ("bash", "bash", "/usr/bin/bash", "O clássico de todo Linux"),
    ("nushell", "Nushell", os.path.join(HOME, ".local/bin/nu"),
     "Dados estruturados, pipeline tipado (baixa o binário)"),
]

ZSHRC = (os.path.expanduser(os.environ["SIRIUS_ZSHRC"])
         if os.environ.get("SIRIUS_ZSHRC")
         else os.path.join(HOME, ".dotfiles/zsh/.zshrc")
         if os.path.exists(os.path.join(HOME, ".dotfiles/zsh/.zshrc"))
         else os.path.join(HOME, ".zshrc"))
INIT_CACHE_HELPER = [
    "# Init cacheado: sem spawn de processo a cada abertura do terminal.",
    "# Regenera sozinho se o binario for mais novo que o cache.",
    "_sirius_init_cache() {",
    "  local name=$1; shift",
    '  local cache="$HOME/.cache/zsh-init/$name.zsh" bin',
    '  bin=$(command -v "$1") || return 1',
    "  if [[ ! -s $cache || $bin -nt $cache ]]; then",
    '    mkdir -p "${cache:h}"',
    '    "$@" > "$cache.tmp" && mv "$cache.tmp" "$cache"'
    ' && zcompile "$cache" 2>/dev/null',
    "  fi",
    '  source "$cache"',
    "}",
]

BLOCK_START = "# >>> sirius-terminal (plugins) >>>"
BLOCK_END = "# <<< sirius-terminal (plugins) <<<"
FISH_CONF = os.path.join(HOME, ".config/fish/conf.d")
STARSHIP_TOML = os.path.join(HOME, ".config/starship.toml")
STARSHIP_ORIGINAL = STARSHIP_TOML + ".sirius-original"


def cfg():
    try:
        return json.load(open(SETTINGS))
    except Exception:
        return {}


def fetch(url, timeout=60):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def parse_palette(text):
    colors = {}
    for line in text.splitlines():
        parts = line.split()
        if len(parts) == 2 and re.fullmatch(r"#[0-9a-fA-F]{6}", parts[1]):
            colors[parts[0]] = parts[1].lower()
    keys = (["background", "foreground", "cursor"] +
            ["color%d" % i for i in range(16)])
    return [colors.get(k, "") for k in keys]


def palettes():
    try:
        cache = json.load(open(CACHE))
    except Exception:
        cache = {}
    missing = [t for t in THEMES if t[0] not in cache]
    if missing:
        def one(theme):
            try:
                text = fetch(THEME_RAW + theme[2], 20).decode(
                    "utf-8", "replace")
                return theme[0], parse_palette(text)
            except Exception:
                return theme[0], []
        with concurrent.futures.ThreadPoolExecutor(8) as ex:
            for tid, colors in ex.map(one, missing):
                if colors and colors[0]:
                    cache[tid] = colors
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        with open(CACHE, "w") as fh:
            json.dump(cache, fh)
    return cache


def zsh_enabled():
    enabled = cfg().get("sysZshPlugins") or []
    return [p for p in enabled if any(p == x[0] for x in ZSH_PLUGINS)]


def fish_state(pid):
    on = os.path.join(FISH_CONF, "sirius-%s.fish" % pid)
    off = on + ".off"
    if os.path.exists(on):
        return True, True
    if os.path.exists(off):
        return True, False
    return False, False


def _sirius_preview(c):
    """Preview do tema Sirius no catalogo: fundo + ANSI da paleta
    efetiva, da mesma fonte que o apply-kitty escreve."""
    try:
        spec = importlib.util.spec_from_file_location(
            "sirius_system", os.path.join(SHELL_DIR, "scripts/system.py"))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        colors = mod.kitty_colors(c)
        return [colors["background"]] + \
            [colors["color%d" % i] for i in range(1, 7)] + \
            [colors["foreground"]]
    except Exception:
        return []

def cmd_catalog():
    c = cfg()
    pals = palettes()
    themes = [{
        "id": "sirius", "name": "Sirius (segue a paleta)", "file": "sirius",
        "desc": "Cores geradas da paleta da shell, acompanham o wallpaper",
        "installed": True, "colors": _sirius_preview(c)}, {
        "id": "atual", "name": "Atual (sem tema da Sirius)", "file": "",
        "desc": "As cores que o Kitty já usa hoje",
        "installed": True, "colors": []}]
    for tid, name, fname, desc in THEMES:
        themes.append({
            "id": tid, "name": name, "file": fname, "desc": desc,
            "installed": os.path.exists(os.path.join(KITTY_THEMES, fname)),
            "colors": pals.get(tid, [])})
    presets = [{"id": pid, "name": name, "desc": desc}
               for pid, name, desc in PRESETS]
    zenabled = zsh_enabled()
    zplugins = []
    for pid, name, repo, _extra, desc in ZSH_PLUGINS:
        downloaded = True
        if repo and not repo.startswith("OMZP::"):
            downloaded = os.path.isdir(os.path.join(
                HOME, ".local/share/zinit/plugins",
                repo.replace("/", "---")))
        elif repo:
            downloaded = pid in zenabled
        zplugins.append({"id": pid, "name": name, "desc": desc,
                         "downloaded": downloaded,
                         "on": pid in zenabled})
    fplugins = []
    for pid, name, _url, desc in FISH_PLUGINS:
        downloaded, on = fish_state(pid)
        fplugins.append({"id": pid, "name": name, "desc": desc,
                         "downloaded": downloaded, "on": on})
    shells = [{"id": sid, "name": name, "path": path, "desc": desc,
               "installed": os.path.exists(path)}
              for sid, name, path, desc in SHELLS]
    emulators = []
    for eid, name, cmd, desktop, pkg, method, desc in EMULATORS:
        path = emulator_path((eid, name, cmd, desktop, pkg, method, desc))
        emulators.append({"id": eid, "name": name, "cmd": cmd,
                          "desktop": desktop, "pkg": pkg,
                          "method": method, "desc": desc,
                          "installed": bool(path), "path": path})
    print(json.dumps({
        "themes": themes, "presets": presets, "zshPlugins": zplugins,
        "fishPlugins": fplugins, "shells": shells,
        "emulators": emulators,
        "starshipOriginalSaved": os.path.exists(STARSHIP_ORIGINAL)},
        ensure_ascii=False))


def theme_of(tid):
    return next((t for t in THEMES if t[0] == tid), None)


def cmd_theme_install(tid):
    theme = theme_of(tid)
    if not theme:
        print(json.dumps({"ok": False, "error": "tema desconhecido"}))
        return
    try:
        blob = fetch(THEME_RAW + theme[2], 60)
        if b"background" not in blob:
            raise RuntimeError("arquivo de tema inesperado")
        os.makedirs(KITTY_THEMES, exist_ok=True)
        with open(os.path.join(KITTY_THEMES, theme[2]), "wb") as fh:
            fh.write(blob)
        print(json.dumps({"ok": True, "id": tid}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:160]}))


def cmd_theme_remove(tid):
    theme = theme_of(tid)
    if theme:
        try:
            os.remove(os.path.join(KITTY_THEMES, theme[2]))
        except FileNotFoundError:
            pass
    print(json.dumps({"ok": True, "id": tid}))


def cmd_starship_apply(pid):
    if pid not in [p[0] for p in PRESETS]:
        print(json.dumps({"ok": False, "error": "preset desconhecido"}))
        return
    try:
        os.makedirs(os.path.dirname(STARSHIP_TOML), exist_ok=True)
        if not os.path.exists(STARSHIP_ORIGINAL) and \
                os.path.exists(STARSHIP_TOML):
            shutil.copy2(STARSHIP_TOML, STARSHIP_ORIGINAL)
        if pid == "original":
            if os.path.exists(STARSHIP_ORIGINAL):
                shutil.copy2(STARSHIP_ORIGINAL, STARSHIP_TOML)
            print(json.dumps({"ok": True, "id": pid}))
            return
        r = subprocess.run(
            ["starship", "preset", pid, "-o", STARSHIP_TOML, "-f"],
            capture_output=True, text=True, timeout=30)
        ok = r.returncode == 0 and os.path.exists(STARSHIP_TOML)
        print(json.dumps({"ok": ok, "id": pid,
                          "error": (r.stderr or "")[:160]}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:160]}))


def write_zsh_block(enabled):
    try:
        text = open(ZSHRC).read()
    except FileNotFoundError:
        text = ""
    text = re.sub(re.escape(BLOCK_START) + r".*?" + re.escape(BLOCK_END) +
                  r"\n?", "", text, flags=re.S).rstrip() + "\n"
    lines = [BLOCK_START,
             "# Gerenciado pela Sirius Shell (Configurações > Terminal).",
             "# Desligar um plugin na Sirius tira a linha daqui."]
    if any(pid in enabled for pid in ("zoxide", "atuin")):
        lines.extend(INIT_CACHE_HELPER)
    for pid, _name, repo, extra, _desc in ZSH_PLUGINS:
        if pid not in enabled:
            continue
        if repo and repo.startswith("OMZP::"):
            lines.append("zinit snippet " + repo)
        elif repo:
            lines.append("zinit light " + repo)
        lines.extend(extra)
    lines.append(BLOCK_END)
    if enabled:
        text += "\n" + "\n".join(lines) + "\n"
    with open(ZSHRC, "w") as fh:
        fh.write(text)


def cmd_zsh_plugin(pid, on):
    plugin = next((p for p in ZSH_PLUGINS if p[0] == pid), None)
    if not plugin:
        print(json.dumps({"ok": False, "error": "plugin desconhecido"}))
        return
    enabled = zsh_enabled()
    try:
        if on and plugin[2] and not plugin[2].startswith("OMZP::"):
            dest = os.path.join(HOME, ".local/share/zinit/plugins",
                                plugin[2].replace("/", "---"))
            if not os.path.isdir(dest):
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                r = subprocess.run(
                    ["git", "clone", "--depth", "1",
                     "https://github.com/" + plugin[2] + ".git", dest],
                    capture_output=True, text=True, timeout=180)
                if r.returncode != 0:
                    shutil.rmtree(dest, ignore_errors=True)
                    raise RuntimeError((r.stderr or "git clone falhou")[-160:])
        if on and pid not in enabled:
            enabled.append(pid)
        if not on and pid in enabled:
            enabled.remove(pid)
        write_zsh_block(enabled)
        print(json.dumps({"ok": True, "id": pid, "on": on,
                          "enabled": enabled}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:200]}))


def cmd_fish_plugin(pid, on):
    plugin = next((p for p in FISH_PLUGINS if p[0] == pid), None)
    if not plugin:
        print(json.dumps({"ok": False, "error": "plugin desconhecido"}))
        return
    path = os.path.join(FISH_CONF, "sirius-%s.fish" % pid)
    off = path + ".off"
    try:
        # autopair e pisces fazem a mesma coisa: um de cada vez
        if on and pid in ("autopair", "pisces"):
            other = "pisces" if pid == "autopair" else "autopair"
            opath = os.path.join(FISH_CONF, "sirius-%s.fish" % other)
            if os.path.exists(opath):
                os.rename(opath, opath + ".off")
        if on:
            if os.path.exists(off):
                os.rename(off, path)
            elif not os.path.exists(path):
                blob = fetch(plugin[2], 60)
                os.makedirs(FISH_CONF, exist_ok=True)
                with open(path, "wb") as fh:
                    fh.write(b"# Baixado pela Sirius Shell de " +
                             plugin[2].encode() + b"\n" + blob)
        else:
            if os.path.exists(path):
                os.rename(path, off)
        print(json.dumps({"ok": True, "id": pid, "on": on}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:200]}))


def cmd_shell_install(sid):
    if sid != "nushell":
        print(json.dumps({"ok": False, "error": "shell sem download"}))
        return
    try:
        version = ""
        try:
            api = json.loads(fetch(
                "https://api.github.com/repos/nushell/nushell"
                "/releases/latest", 30))
            url = next(a["browser_download_url"] for a in api["assets"]
                       if a["name"].endswith(
                           "x86_64-unknown-linux-gnu.tar.gz"))
            version = api.get("tag_name", "")
        except Exception:
            # API com rate limit: o redirect do /releases/latest
            # entrega a tag, e o nome do asset segue o padrao.
            req = urllib.request.Request(
                "https://github.com/nushell/nushell/releases/latest",
                headers=UA)
            with urllib.request.urlopen(req, timeout=30) as r:
                version = r.geturl().rstrip("/").split("/")[-1]
            url = ("https://github.com/nushell/nushell/releases/download/"
                   "%s/nu-%s-x86_64-unknown-linux-gnu.tar.gz"
                   % (version, version))
        blob = fetch(url, 300)
        dest = os.path.join(HOME, ".local/bin/nu")
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as tar:
            member = next(m for m in tar.getmembers()
                          if os.path.basename(m.name) == "nu" and m.isfile())
            with tar.extractfile(member) as src, open(dest, "wb") as out:
                shutil.copyfileobj(src, out)
        os.chmod(dest, 0o755)
        print(json.dumps({"ok": True, "id": sid, "path": dest,
                          "version": version}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:200]}))


# (id, nome, comando, .desktop, pacote pacman, metodo, descricao)
# metodo: "appimage" baixa sem sudo; "pacman" abre o Kitty com
# sudo pacman pro usuario digitar a senha (a Sirius nunca ve).
EMULATORS = [
    ("kitty", "Kitty", "kitty", "kitty.desktop", "kitty", "pacman",
     "GPU, abas, ligaduras e imagens no terminal"),
    ("alacritty", "Alacritty", "alacritty", "Alacritty.desktop",
     "alacritty", "pacman", "Rápido e minimalista, sem abas"),
    ("wezterm", "WezTerm", "wezterm", "org.wezfurlong.wezterm.desktop",
     "wezterm", "appimage", "Config em Lua, multiplexador embutido"),
    ("foot", "foot", "foot", "foot.desktop", "foot", "pacman",
     "Leve e rápido, feito pra Wayland"),
    ("ghostty", "Ghostty", "ghostty", "com.mitchellh.ghostty.desktop",
     "ghostty", "pacman", "Rápido, nativo e com shaders"),
    ("ptyxis", "Ptyxis", "ptyxis", "org.gnome.Ptyxis.desktop",
     "ptyxis", "pacman", "Terminal moderno do GNOME"),
    ("konsole", "Konsole", "konsole", "org.kde.konsole.desktop",
     "konsole", "pacman", "Terminal do KDE, cheio de recursos"),
    ("gnome-terminal", "GNOME Terminal", "gnome-terminal",
     "org.gnome.Terminal.desktop", "gnome-terminal", "pacman",
     "O clássico do GNOME"),
    ("rio", "Rio", "rio", "rio.desktop", "rio", "pacman",
     "Rust + WebGPU, renderização moderna"),
    ("contour", "Contour", "contour", "contour.desktop", "contour",
     "pacman", "Moderno, com imagens e ligaduras"),
    ("xterm", "xterm", "xterm", "xterm.desktop", "xterm", "pacman",
     "O clássico do X11 (roda via XWayland)"),
]
WEZTERM_APPIMAGE = ("https://github.com/wez/wezterm/releases/download/"
    "20240203-110809-5046fc22/"
    "WezTerm-20240203-110809-5046fc22-Ubuntu20.04.AppImage")
HYPR_DIR = _config_dir("SIRIUS_HYPR_DIR", "hypr", "hypr")


def emulator_of(eid):
    return next((e for e in EMULATORS if e[0] == eid), None)


def emulator_path(emu):
    local = os.path.join(HOME, ".local/bin", emu[2])
    if os.path.exists(local):
        return local
    return shutil.which(emu[2]) or ""


def session_env():
    env = dict(os.environ)
    env.setdefault("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
    env.setdefault("WAYLAND_DISPLAY", "wayland-1")
    hypr = os.path.join(env["XDG_RUNTIME_DIR"], "hypr")
    if os.path.isdir(hypr) and os.listdir(hypr):
        env.setdefault("HYPRLAND_INSTANCE_SIGNATURE",
                       sorted(os.listdir(hypr))[0])
    return env


def cmd_emulator_install(eid):
    emu = emulator_of(eid)
    if not emu:
        print(json.dumps({"ok": False, "error": "terminal desconhecido"}))
        return
    if emu[5] != "appimage":
        print(json.dumps({"ok": False,
                          "error": "instala via pacman (pede senha)"}))
        return
    try:
        opt = os.path.join(HOME, ".local/opt/wezterm")
        os.makedirs(opt, exist_ok=True)
        appimage = os.path.join(opt, "WezTerm.AppImage")
        blob = fetch(WEZTERM_APPIMAGE, 600)
        if len(blob) < 1000000:
            raise RuntimeError("download pequeno demais")
        with open(appimage, "wb") as fh:
            fh.write(blob)
        os.chmod(appimage, 0o755)
        wrapper = os.path.join(HOME, ".local/bin/wezterm")
        os.makedirs(os.path.dirname(wrapper), exist_ok=True)
        with open(wrapper, "w") as fh:
            fh.write("#!/bin/sh\n# Instalado pela Sirius Shell\n"
                     "exec %s --appimage-extract-and-run \"$@\"\n"
                     % appimage)
        os.chmod(wrapper, 0o755)
        apps = os.path.join(HOME, ".local/share/applications")
        os.makedirs(apps, exist_ok=True)
        with open(os.path.join(apps, emu[3]), "w") as fh:
            fh.write("[Desktop Entry]\nType=Application\n"
                     "Name=WezTerm\nComment=Terminal instalado pela "
                     "Sirius Shell\nExec=%s\nIcon=utilities-terminal\n"
                     "Categories=System;TerminalEmulator;\n"
                     "Terminal=false\n" % wrapper)
        print(json.dumps({"ok": True, "id": eid, "path": wrapper,
                          "desktop": emu[3]}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:200]}))


def cmd_emulator_pacman(eid):
    emu = emulator_of(eid)
    if not emu:
        print(json.dumps({"ok": False, "error": "terminal desconhecido"}))
        return
    # Abre o Kitty com o pacman: a senha e digitada pelo usuario,
    # a Sirius nao ve nem guarda.
    script = ("echo %s; "
              "sudo pacman -S --needed %s; echo; "
              "echo %s; "
              "read -p %s"
              % (shlex.quote(tr("Instalando {name} (pacote {pkg}) — digite sua senha:").format(name=emu[1], pkg=emu[4])),
                 emu[4],
                 shlex.quote(tr("Terminou. Pode fechar e voltar pras Configurações.")),
                 shlex.quote(tr("Enter pra fechar..."))))
    try:
        subprocess.Popen(["kitty", "--title", tr("Sirius: instalar ") + emu[1],
                          "bash", "-c", script],
                         env=session_env(), start_new_session=True,
                         stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL)
        print(json.dumps({"ok": True, "id": eid, "pacman": True}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:200]}))


def cmd_emulator_default(eid):
    emu = emulator_of(eid)
    if not emu:
        print(json.dumps({"ok": False, "error": "terminal desconhecido"}))
        return
    path = emulator_path(emu)
    if not path:
        print(json.dumps({"ok": False, "error": "nao instalado"}))
        return
    try:
        # Super+Q respeita: arquivo gerenciado com unbind + bind novos,
        # require no fim do keybinds.lua (depois do sirius-keybinds).
        # Kitty padrao = arquivo vazio, vale o bind original dele.
        managed = os.path.join(HYPR_DIR, "sirius-terminal.lua")
        if eid == "kitty":
            # Kitty novo custa ~865ms fixos na lata do autor (medido,
            # mesmo com -c NONE); janela nova numa instancia viva abre
            # em ~20ms. Servidor hidden no login (~61MB PSS) faz ate a
            # primeira abertura ser rapida. Super+Q fala com ele.
            content = (
                "-- Gerado pela Sirius Shell (Configuracoes > "
                "Terminal).\n"
                "-- Kitty em instancia unica: servidor hidden no login, "
                "janela nova sem pagar a subida do processo.\n"
                "hl.unbind(\"SUPER + Q\")\n"
                "hl.bind(\"SUPER + Q\", "
                "hl.dsp.exec_cmd(\"kitty --single-instance\"))\n"
                "hl.on(\"hyprland.start\", function()\n"
                "  hl.exec_cmd(\"kitty --single-instance "
                "--start-as=hidden\")\n"
                "end)\n")
        else:
            content = ("-- Gerado pela Sirius Shell (Configuracoes > "
                       "Terminal).\n"
                       "-- Terminal padrao: %s. Apagar este arquivo e o "
                       "require volta pro Kitty.\n"
                       "hl.unbind(\"SUPER + Q\")\n"
                       "hl.bind(\"SUPER + Q\", "
                       "hl.dsp.exec_cmd(\"%s\"))\n" % (emu[1], path))
        with open(managed, "w") as fh:
            fh.write(content)
        kb = os.path.join(HYPR_DIR, "keybinds.lua")
        txt = open(kb).read()
        if "sirius-terminal" not in txt:
            with open(kb, "a") as fh:
                fh.write('\n-- Sirius Shell: terminal padrao (Super+Q)\n'
                         'require("sirius-terminal")\n')
        subprocess.run(["hyprctl", "reload"], capture_output=True,
                       text=True, env=session_env(), timeout=20)
        subprocess.run(["gsettings", "set",
                        "org.gnome.desktop.default-applications.terminal",
                        "exec", path], capture_output=True, timeout=20)
        envdir = os.path.join(HOME, ".config/environment.d")
        os.makedirs(envdir, exist_ok=True)
        with open(os.path.join(envdir, "sirius-terminal.conf"), "w") as fh:
            fh.write("TERMINAL=%s\n" % path)
        print(json.dumps({"ok": True, "id": eid, "desktop": emu[3],
                          "path": path}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)[:200]}))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    arg = sys.argv[2] if len(sys.argv) > 2 else ""
    arg2 = sys.argv[3] if len(sys.argv) > 3 else ""
    if cmd == "catalog":
        cmd_catalog()
    elif cmd == "theme-install":
        cmd_theme_install(arg)
    elif cmd == "theme-remove":
        cmd_theme_remove(arg)
    elif cmd == "starship-apply":
        cmd_starship_apply(arg)
    elif cmd == "zsh-plugin":
        cmd_zsh_plugin(arg, arg2 == "on")
    elif cmd == "fish-plugin":
        cmd_fish_plugin(arg, arg2 == "on")
    elif cmd == "shell-install":
        cmd_shell_install(arg)
    elif cmd == "emulator-install":
        cmd_emulator_install(arg)
    elif cmd == "emulator-pacman":
        cmd_emulator_pacman(arg)
    elif cmd == "emulator-default":
        cmd_emulator_default(arg)
    else:
        sys.exit(2)
