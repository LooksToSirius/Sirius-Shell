#!/usr/bin/env python3
"""Fetch do widget de desktop: sistema real, sem inventar nada.

Imprime um JSON de uma linha com usuario/host, sistema
(/etc/os-release), kernel, uptime, pacotes, shell, WM e terminal.
Tudo leitura local barata; o widget so chama com o desktop ligado
e o widget visivel, a cada 60s (uptime tem resolucao de minuto).

Uso: fetch.py [--shell /usr/bin/zsh] [--terminal kitty]
Os argumentos sao o que a Sirius tem configurado (sysTermShell /
sysTermEmulator); sem eles vale o ambiente da sessao ($SHELL,
$TERMINAL). Campo que nao da pra saber de verdade volta "" e o
widget mostra "—", nunca um chute.
"""
import argparse
import getpass
import json
import os
import platform
import shutil
import socket
import subprocess
import sys


def parse_os_release(text):
    """PRETTY_NAME (ou NAME) do os-release; "" se nao houver."""
    fields = {}
    for line in text.splitlines():
        if "=" not in line or line.lstrip().startswith("#"):
            continue
        key, _, value = line.partition("=")
        fields[key.strip()] = value.strip().strip('"').strip("'")
    return fields.get("PRETTY_NAME") or fields.get("NAME") or ""


def read_os_name(path="/etc/os-release"):
    try:
        with open(path, encoding="utf-8") as fh:
            return parse_os_release(fh.read())
    except OSError:
        return ""


def uptime_seconds(path="/proc/uptime"):
    try:
        with open(path, encoding="utf-8") as fh:
            return int(float(fh.read().split()[0]))
    except (OSError, ValueError, IndexError):
        return -1


def format_uptime(seconds):
    """'3d 4h 12m' / '4h 12m' / '12m'; "" pra desconhecido."""
    if seconds is None or seconds < 0:
        return ""
    days, rem = divmod(int(seconds), 86400)
    hours, rem = divmod(rem, 3600)
    minutes = rem // 60
    if days:
        return f"{days}d {hours}h {minutes}m"
    if hours:
        return f"{hours}h {minutes}m"
    return f"{minutes}m"


def _count_dir_entries(path):
    try:
        return sum(1 for name in os.listdir(path)
                   if os.path.isdir(os.path.join(path, name)))
    except OSError:
        return -1


def _count_dpkg(path="/var/lib/dpkg/status"):
    try:
        count = 0
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.startswith("Package:"):
                    count += 1
        return count
    except OSError:
        return -1


def _run_count(argv):
    try:
        out = subprocess.run(argv, capture_output=True, text=True,
                             timeout=3)
    except (OSError, subprocess.TimeoutExpired):
        return -1
    if out.returncode != 0:
        return -1
    return len([line for line in out.stdout.splitlines() if line.strip()])


def count_packages(pacman_local="/var/lib/pacman/local",
                   dpkg_status="/var/lib/dpkg/status"):
    """(quantidade, gerenciador); (-1, "") se nenhum conhecido.

    pacman/dpkg contam pelo banco local em disco (sem processo);
    os outros so rodam se o binario existe, com timeout curto.
    """
    if os.path.isdir(pacman_local):
        n = _count_dir_entries(pacman_local)
        if n >= 0:
            return n, "pacman"
    if os.path.isfile(dpkg_status):
        n = _count_dpkg(dpkg_status)
        if n >= 0:
            return n, "dpkg"
    for argv, name in ((["rpm", "-qa"], "rpm"),
                       (["apk", "info"], "apk"),
                       (["xbps-query", "-l"], "xbps"),
                       (["qlist", "-I"], "portage"),
                       (["nix-store", "-q", "--requisites",
                         "/run/current-system"], "nix")):
        if shutil.which(argv[0]):
            n = _run_count(argv)
            if n >= 0:
                return n, name
    return -1, ""


def base_name(path):
    path = (path or "").strip()
    if not path:
        return ""
    return os.path.basename(path.rstrip("/")) or path


def detect_wm(env):
    """WM/compositor real da sessao; "" se o ambiente nao diz."""
    if env.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return "Hyprland"
    for key in ("XDG_CURRENT_DESKTOP", "XDG_SESSION_DESKTOP",
                "DESKTOP_SESSION"):
        value = (env.get(key) or "").strip()
        if value:
            # XDG_CURRENT_DESKTOP pode ser "Hyprland:wlroots" etc.
            return value.split(":")[0]
    if env.get("SWAYSOCK"):
        return "Sway"
    if env.get("WAYLAND_DISPLAY"):
        return "Wayland"
    return ""


def collect(env=None, shell="", terminal=""):
    env = os.environ if env is None else env
    packages, manager = count_packages()
    uptime = uptime_seconds()
    try:
        user = getpass.getuser()
    except Exception:
        user = env.get("USER") or ""
    return {
        "user": user,
        "host": socket.gethostname(),
        "os": read_os_name(),
        "kernel": platform.release(),
        "uptimeSeconds": uptime,
        "uptime": format_uptime(uptime),
        "packages": packages,
        "packageManager": manager,
        "shell": base_name(shell or env.get("SHELL") or ""),
        "wm": detect_wm(env),
        "terminal": base_name(terminal or env.get("TERMINAL") or ""),
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shell", default="")
    parser.add_argument("--terminal", default="")
    args = parser.parse_args(argv)
    print(json.dumps(collect(shell=args.shell, terminal=args.terminal),
                     ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
