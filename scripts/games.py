#!/usr/bin/env python3
"""Backend de jogos da Sirius Shell.

  games.py status                 -> JSON ferramentas/estado real
  games.py install ID [--print]   -> abre terminal do usuario com
                                     pacman/AUR (senha digitada la;
                                     nunca sudo silencioso)
  games.py mangohud-set K V       -> ~/.config/MangoHud/MangoHud.conf
  games.py gamemode-set K V       -> ~/.config/gamemode.ini
  games.py governor-set NOME [--print]
  games.py gpu-perf-set NIVEL [--print]
  games.py launch-options [flags] -> opcoes de inicializacao Steam

Ausente e ausente: nada e inventado. Governor/GPU exigem root,
entao abrem terminal pro usuario confirmar com a propria senha.
"""
import json, os, re, shlex, shutil, subprocess, sys
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from sirius_i18n import tr

HOME = os.path.expanduser("~")
XDG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
MANGOHUD_CONF = os.path.join(XDG, "MangoHud", "MangoHud.conf")
GAMEMODE_INI = os.path.join(XDG, "gamemode.ini")

# id, nome, binarios, pacotes oficiais, pacotes AUR, descricao
TOOLS = [
    ("mangohud", "MangoHud", ["mangohud"], ["mangohud", "lib32-mangohud"], [],
     "Overlay de FPS, frametime, CPU/GPU"),
    ("gamemode", "GameMode", ["gamemoded", "gamemoderun"],
     ["gamemode", "lib32-gamemode"], [], "Otimiza CPU/GPU enquanto joga"),
    ("gamescope", "Gamescope", ["gamescope"], ["gamescope"], [],
     "Micro-compositor: escala, HDR, frame limit"),
    ("goverlay", "GOverlay", ["goverlay"], [], ["goverlay-bin"],
     "Interface grafica pro MangoHud"),
    ("protonup-qt", "ProtonUp-Qt", ["protonup-qt"], [], ["protonup-qt"],
     "Instala Proton-GE e Wine-GE"),
    ("wine", "Wine", ["wine"], ["wine", "wine-mono", "wine-gecko"], [],
     "Roda programas Windows"),
    ("lutris", "Lutris", ["lutris"], ["lutris"], [],
     "Gerenciador de jogos fora da Steam"),
    ("heroic", "Heroic Games Launcher", ["heroic"], [],
     ["heroic-games-launcher-bin"], "Epic, GOG e Amazon Games"),
    ("steam", "Steam", ["steam"], ["steam"], [], "Loja e biblioteca Steam"),
    ("bottles", "Bottles", ["bottles"], ["bottles"], [],
     "Prefixos Wine isolados por jogo"),
    ("vkbasalt", "vkBasalt", ["vkbasalt"], ["vkbasalt", "lib32-vkbasalt"], [],
     "Pos-processamento Vulkan (CAS, FXAA, SMAA)"),
]
TOOL = {t[0]: t for t in TOOLS}


def pacman_version(pkg):
    if not shutil.which("pacman"):
        return None
    try:
        r = subprocess.run(["pacman", "-Q", pkg], capture_output=True,
                           text=True, timeout=5)
    except Exception:
        return None
    if r.returncode != 0:
        return None
    parts = r.stdout.strip().split()
    return parts[1] if len(parts) > 1 else ""


def aur_helper():
    for h in ("yay", "paru"):
        if shutil.which(h):
            return h
    return None


def tool_status(t):
    tid, name, bins, pkgs, aur, desc = t
    path = next((shutil.which(b) for b in bins if shutil.which(b)), None)
    versions = {p: pacman_version(p) for p in pkgs + aur}
    installed_pkgs = [p for p, v in versions.items() if v is not None]
    return {
        "id": tid, "name": name, "description": desc,
        "installed": bool(path or installed_pkgs),
        "path": path,
        "version": next((versions[p] for p in installed_pkgs), None),
        "packages": pkgs + aur,
        "installedPackages": installed_pkgs,
        "source": "aur" if aur and not pkgs else "pacman",
        "installCommand": install_command(tid),
    }


def install_command(tid):
    t = TOOL.get(tid)
    if not t:
        return None
    _, _, _, pkgs, aur, _ = t
    if pkgs:
        return "sudo pacman -S --needed " + " ".join(pkgs)
    helper = aur_helper()
    if helper:
        return "%s -S --needed %s" % (helper, " ".join(aur))
    return None  # AUR sem helper: honesto, sem comando falso


def session_env():
    env = dict(os.environ)
    env.setdefault("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
    env.setdefault("WAYLAND_DISPLAY", "wayland-1")
    return env


def open_terminal(title, script):
    for term, args in (("kitty", ["--title", title]),
                       ("alacritty", ["--title", title]),
                       ("foot", ["--title", title])):
        if shutil.which(term):
            subprocess.Popen([term] + args + ["bash", "-c", script],
                             env=session_env(), start_new_session=True,
                             stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL)
            return term
    return None


def cmd_install(tid, print_only=False):
    t = TOOL.get(tid)
    if not t:
        return {"ok": False, "error": "ferramenta desconhecida"}
    cmd = install_command(tid)
    if not cmd:
        return {"ok": False, "id": tid,
                "error": "pacote AUR e nenhum helper (yay/paru) instalado",
                "packages": t[4]}
    if print_only:
        return {"ok": True, "id": tid, "command": cmd}
    script = ("echo %s; echo '$ %s'; %s; echo; "
              "echo %s; "
              "read -p %s" % (shlex.quote(tr("Sirius: instalar ") + t[1]),
                               cmd, cmd,
                               shlex.quote(tr("Terminou. Pode fechar e voltar pras Configurações.")),
                               shlex.quote(tr("Enter pra fechar..."))))
    term = open_terminal(tr("Sirius: instalar ") + t[1], script)
    if not term:
        return {"ok": False, "id": tid, "command": cmd,
                "error": "nenhum terminal encontrado; rode o comando"}
    return {"ok": True, "id": tid, "command": cmd, "terminal": term}


# ---------- MangoHud ----------
MANGOHUD_KEYS = {
    "fps", "frametime", "frame_timing", "cpu_stats", "cpu_temp",
    "gpu_stats", "gpu_temp", "ram", "vram", "procmem", "io_read",
    "io_write", "arch", "wine", "engine_version", "vulkan_driver",
    "gamemode", "battery", "time", "version", "position", "fps_limit",
    "font_size", "background_alpha", "toggle_hud", "no_display",
    "horizontal", "compact", "legacy_layout", "width", "height",
    "table_columns", "gpu_name", "cpu_mhz", "core_load", "resolution",
    "refresh_rate", "display_server", "present_mode", "throttling_status",
    "fps_color_change", "text_color", "background_color", "gpu_color",
    "cpu_color", "frametime_color", "vram_color", "ram_color",
}
MANGOHUD_PRESETS = {
    "compacto": {"fps": None, "frametime": None, "compact": None,
                 "horizontal": None, "legacy_layout": "0"},
    "completo": {"fps": None, "frametime": None, "frame_timing": "1",
                 "cpu_stats": None, "cpu_temp": None, "gpu_stats": None,
                 "gpu_temp": None, "ram": None, "vram": None,
                 "gamemode": None, "wine": None, "position": "top-left"},
    "minimo": {"fps": None, "position": "top-left", "background_alpha": "0.4"},
}


def parse_mangohud(path=None):
    path = path or MANGOHUD_CONF
    out = {}
    try:
        for line in open(path, encoding="utf-8", errors="replace"):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            if "=" in line:
                k, v = line.split("=", 1)
                out[k.strip()] = v.strip()
            else:
                out[line] = None
    except OSError:
        return None
    return out


def _backup_once(path):
    bak = path + ".sirius-bak"
    if os.path.exists(path) and not os.path.exists(bak):
        shutil.copy2(path, bak)


def set_mangohud(key, value, path=None):
    """value None/'1'/'on' liga (linha sem =), '0'/'off' remove."""
    path = path or MANGOHUD_CONF
    if key not in MANGOHUD_KEYS:
        return {"ok": False, "error": "chave MangoHud desconhecida: " + key}
    if value is not None and not re.fullmatch(r"[A-Za-z0-9_.,:+-]{1,64}", value):
        return {"ok": False, "error": "valor invalido"}
    lines = []
    if os.path.exists(path):
        lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    _backup_once(path)
    out, done = [], False
    for line in lines:
        s = line.strip()
        k = s.split("=", 1)[0].strip() if s and not s.startswith("#") else None
        if k == key:
            if done:
                continue
            done = True
            if value in ("0", "off", "false"):
                continue
            out.append(key if value in (None, "1", "on", "true")
                       else "%s=%s" % (key, value))
        else:
            out.append(line)
    if not done and value not in ("0", "off", "false"):
        out.append(key if value in (None, "1", "on", "true")
                   else "%s=%s" % (key, value))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out) + "\n")
    return {"ok": True, "key": key, "config": parse_mangohud(path)}


def apply_mangohud_preset(name, path=None):
    preset = MANGOHUD_PRESETS.get(name)
    if not preset:
        return {"ok": False, "error": "preset desconhecido",
                "presets": sorted(MANGOHUD_PRESETS)}
    for k, v in preset.items():
        r = set_mangohud(k, v, path)
        if not r["ok"]:
            return r
    return {"ok": True, "preset": name, "config": parse_mangohud(path or MANGOHUD_CONF)}


# ---------- GameMode ----------
GAMEMODE_KEYS = {
    ("general", "softrealtime"), ("general", "renice"),
    ("general", "ioprio"), ("general", "inhibit_screensaver"),
    ("general", "desiredgov"), ("general", "defaultgov"),
    ("cpu", "park_cores"), ("cpu", "pin_cores"),
    ("gpu", "apply_gpu_optimisations"), ("gpu", "gpu_device"),
    ("gpu", "amd_performance_level"),
}


def parse_ini(path):
    out, section = {}, None
    try:
        for line in open(path, encoding="utf-8", errors="replace"):
            s = line.strip()
            if not s or s.startswith(("#", ";")):
                continue
            if s.startswith("[") and s.endswith("]"):
                section = s[1:-1].strip()
                out.setdefault(section, {})
            elif "=" in s and section:
                k, v = s.split("=", 1)
                out[section][k.strip()] = v.strip()
    except OSError:
        return None
    return out


def set_gamemode(section, key, value, path=None):
    path = path or GAMEMODE_INI
    if (section, key) not in GAMEMODE_KEYS:
        return {"ok": False, "error": "chave gamemode desconhecida"}
    if not re.fullmatch(r"[A-Za-z0-9_.,:+-]{1,64}", value):
        return {"ok": False, "error": "valor invalido"}
    _backup_once(path)
    lines = []
    if os.path.exists(path):
        lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    out, cur, done, seen_section = [], None, False, False
    for line in lines:
        s = line.strip()
        if s.startswith("[") and s.endswith("]"):
            if cur == section and not done:
                out.append("%s=%s" % (key, value)); done = True
            cur = s[1:-1].strip()
            seen_section = seen_section or cur == section
            out.append(line); continue
        if cur == section and "=" in s and s.split("=", 1)[0].strip() == key:
            if not done:
                out.append("%s=%s" % (key, value)); done = True
            continue
        out.append(line)
    if not done:
        if not seen_section:
            out.append("[%s]" % section)
        out.append("%s=%s" % (key, value))
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out) + "\n")
    return {"ok": True, "config": parse_ini(path)}


def gamemode_active():
    if not shutil.which("gamemoded"):
        return None
    try:
        r = subprocess.run(["gamemoded", "-s"], capture_output=True,
                           text=True, timeout=5)
        return "active" in r.stdout.lower() and "inactive" not in r.stdout.lower()
    except Exception:
        return None


# ---------- CPU governor / GPU AMD ----------
def cpu_governors(sysfs="/sys/devices/system/cpu"):
    cur, avail = set(), set()
    try:
        names = sorted(os.listdir(sysfs))
    except OSError:
        return {"available": [], "current": []}
    for n in names:
        base = os.path.join(sysfs, n, "cpufreq")
        for fname, acc in (("scaling_governor", cur),
                           ("scaling_available_governors", avail)):
            try:
                acc.update(open(os.path.join(base, fname)).read().split())
            except OSError:
                pass
    return {"available": sorted(avail), "current": sorted(cur)}


def governor_command(name):
    if name not in cpu_governors()["available"]:
        return None
    if shutil.which("cpupower"):
        return "sudo cpupower frequency-set -g " + shlex.quote(name)
    return ("for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; "
            "do echo %s | sudo tee \"$f\" >/dev/null; done" % shlex.quote(name))


def amd_gpus(sysfs="/sys/class/drm"):
    cards = []
    try:
        names = sorted(os.listdir(sysfs))
    except OSError:
        return cards
    for n in names:
        if not re.fullmatch(r"card\d+", n):
            continue
        dev = os.path.join(sysfs, n, "device")
        try:
            vendor = open(os.path.join(dev, "vendor")).read().strip()
        except OSError:
            continue
        if vendor != "0x1002":
            continue
        perf = os.path.join(dev, "power_dpm_force_performance_level")
        level = None
        try:
            level = open(perf).read().strip()
        except OSError:
            pass
        cards.append({"card": n, "performanceLevel": level,
                      "performancePath": perf if level is not None else None})
    return cards


GPU_LEVELS = ("auto", "low", "high", "manual", "profile_standard",
              "profile_min_sclk", "profile_min_mclk", "profile_peak")


def gpu_perf_command(level, card=None):
    if level not in GPU_LEVELS:
        return None
    gpus = [g for g in amd_gpus() if g["performancePath"]
            and (card is None or g["card"] == card)]
    if not gpus:
        return None
    return " && ".join("echo %s | sudo tee %s >/dev/null"
                       % (shlex.quote(level), shlex.quote(g["performancePath"]))
                       for g in gpus)


def run_via_terminal(title, cmd, print_only):
    if not cmd:
        return {"ok": False, "error": "indisponivel nesta maquina"}
    if print_only:
        return {"ok": True, "command": cmd}
    script = ("echo %s; echo '$ %s'; %s; echo; "
              "echo %s; read -p %s"
              % (shlex.quote("Sirius: " + title), cmd, cmd,
                 shlex.quote(tr("Terminou.")),
                 shlex.quote(tr("Enter pra fechar..."))))
    term = open_terminal("Sirius: " + title, script)
    if not term:
        return {"ok": False, "command": cmd,
                "error": "nenhum terminal encontrado; rode o comando"}
    return {"ok": True, "command": cmd, "terminal": term}


# ---------- Launch options Steam ----------
def launch_options(gamemode=False, mangohud=False, gamescope=None,
                   width=None, height=None, fps=None, hdr=False,
                   proton_log=False, env=None):
    parts = []
    if env:
        for k, v in env.items():
            if re.fullmatch(r"[A-Z_][A-Z0-9_]*", k) and \
                    re.fullmatch(r"[A-Za-z0-9_./:+-]{1,128}", str(v)):
                parts.append("%s=%s" % (k, v))
    if proton_log:
        parts.append("PROTON_LOG=1")
    if mangohud and not gamescope:
        parts.append("MANGOHUD=1")
    if gamemode:
        parts.append("gamemoderun")
    if gamescope:
        gs = ["gamescope"]
        if width:
            gs += ["-W", str(int(width))]
        if height:
            gs += ["-H", str(int(height))]
        if fps:
            gs += ["-r", str(int(fps))]
        if hdr:
            gs.append("--hdr-enabled")
        if mangohud:
            gs.append("--mangoapp")
        gs.append("--")
        parts += gs
    parts.append("%command%")
    return " ".join(parts)


def status():
    return {
        "ok": True,
        "aurHelper": aur_helper(),
        "tools": [tool_status(t) for t in TOOLS],
        "mangohud": {"configPath": MANGOHUD_CONF,
                     "config": parse_mangohud(),
                     "presets": sorted(MANGOHUD_PRESETS)},
        "gamemode": {"configPath": GAMEMODE_INI,
                     "config": parse_ini(GAMEMODE_INI),
                     "active": gamemode_active()},
        "cpuGovernor": cpu_governors(),
        "amdGpus": amd_gpus(),
    }


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"
    args = argv[2:]
    print_only = "--print" in args
    args = [a for a in args if a != "--print"]
    if cmd == "status":
        print(json.dumps(status(), ensure_ascii=False))
    elif cmd == "install" and args:
        print(json.dumps(cmd_install(args[0], print_only), ensure_ascii=False))
    elif cmd == "mangohud-set" and len(args) >= 2:
        print(json.dumps(set_mangohud(args[0], args[1]), ensure_ascii=False))
    elif cmd == "mangohud-preset" and args:
        print(json.dumps(apply_mangohud_preset(args[0]), ensure_ascii=False))
    elif cmd == "gamemode-set" and len(args) >= 3:
        print(json.dumps(set_gamemode(args[0], args[1], args[2]),
                         ensure_ascii=False))
    elif cmd == "governor-set" and args:
        print(json.dumps(run_via_terminal(
            "CPU governor " + args[0], governor_command(args[0]), print_only),
            ensure_ascii=False))
    elif cmd == "gpu-perf-set" and args:
        print(json.dumps(run_via_terminal(
            "GPU performance " + args[0],
            gpu_perf_command(args[0], args[1] if len(args) > 1 else None),
            print_only), ensure_ascii=False))
    elif cmd == "launch-options":
        opts = {"gamemode": "--gamemode" in args,
                "mangohud": "--mangohud" in args,
                "gamescope": "--gamescope" in args,
                "hdr": "--hdr" in args,
                "proton_log": "--proton-log" in args}
        for flag, key in (("--width", "width"), ("--height", "height"),
                          ("--fps", "fps")):
            if flag in args:
                opts[key] = int(args[args.index(flag) + 1])
        print(json.dumps({"ok": True, "options": launch_options(**opts)},
                         ensure_ascii=False))
    else:
        print(json.dumps({"ok": False, "error": "uso: games.py status|"
                          "install ID|mangohud-set K V|mangohud-preset N|"
                          "gamemode-set S K V|governor-set N|gpu-perf-set N|"
                          "launch-options [flags]"}))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
