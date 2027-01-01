#!/usr/bin/env python3
"""Perfil generico de quem usa a Sirius, lido do sistema da pessoa.

Nada aqui conhece o autor da shell: nome vem do GECOS ou do login,
maquina do hostname, distro do os-release, foto de candidatos padrao
ou do caminho configurado. Saida JSON numa linha para o QML.
"""
import argparse
import json
import os
import pwd
import socket
import sys


def parse_os_release(text):
    data = {}
    for line in text.splitlines():
        if "=" not in line or line.strip().startswith("#"):
            continue
        key, value = line.split("=", 1)
        data[key.strip()] = value.strip().strip('"').strip("'")
    return data.get("PRETTY_NAME") or data.get("NAME") or ""


# IDs das logos embutidas na shell; ID/ID_LIKE do os-release mapeados
# para elas. Derivada sem logo propria cai na base conhecida.
LOGO_IDS = {
    "arch", "archlinux", "artix", "cachyos", "debian", "deepin",
    "elementary", "endeavouros", "fedora", "garuda", "gentoo", "kali",
    "manjaro", "mint", "mx", "nixos", "opensuse", "pop", "rhel",
    "slackware", "solus", "ubuntu", "void", "zorin",
}
LOGO_ALIASES = {"arch": "archlinux", "pop": "popos",
                "linuxmint": "mint", "opensuse-tumbleweed": "opensuse",
                "opensuse-leap": "opensuse", "suse": "opensuse",
                "centos": "rhel", "rocky": "rhel", "almalinux": "rhel"}


def distro_logo_id(os_release_text):
    data = {}
    for line in os_release_text.splitlines():
        if "=" in line and not line.strip().startswith("#"):
            key, value = line.split("=", 1)
            data[key.strip()] = value.strip().strip('"').strip("'")
    candidates = [data.get("ID", "")] + data.get("ID_LIKE", "").split()
    for cand in candidates:
        cand = cand.lower()
        if cand in LOGO_ALIASES:
            return LOGO_ALIASES[cand]
        if cand in LOGO_IDS:
            return cand
    return ""


def display_name(gecos, username):
    name = (gecos or "").split(",")[0].strip()
    return name or username or ""


def avatar_candidates(home, configured):
    out = []
    if configured:
        out.append(os.path.expanduser(configured))
    out += [os.path.join(home, ".face"), os.path.join(home, ".face.icon"),
            os.path.join(home, "Pictures", "avatar.png"),
            os.path.join(home, "Pictures", "avatar.jpg")]
    return out


def resolve_avatar(home, configured, exists=os.path.isfile):
    for path in avatar_candidates(home, configured):
        if path and exists(path):
            return path
    return ""


def uptime_seconds(text):
    try:
        return int(float(text.split()[0]))
    except (ValueError, IndexError):
        return 0


def collect(configured_avatar=""):
    home = os.path.expanduser("~")
    username = os.environ.get("USER") or ""
    gecos = ""
    try:
        entry = pwd.getpwuid(os.getuid())
        username = username or entry.pw_name
        gecos = entry.pw_gecos
        home = entry.pw_dir or home
    except KeyError:
        pass
    distro = ""
    distro_id = ""
    try:
        with open("/etc/os-release", encoding="utf-8") as fh:
            text = fh.read()
            distro = parse_os_release(text)
            distro_id = distro_logo_id(text)
    except OSError:
        pass
    uptime = 0
    try:
        with open("/proc/uptime", encoding="utf-8") as fh:
            uptime = uptime_seconds(fh.read())
    except OSError:
        pass
    return {
        "username": username,
        "name": display_name(gecos, username),
        "hostname": socket.gethostname(),
        "distro": distro,
        "distroId": distro_id,
        "uptime": uptime,
        "avatar": resolve_avatar(home, configured_avatar),
    }


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument("--avatar", default="")
    args = parser.parse_args(argv)
    json.dump(collect(args.avatar), sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
