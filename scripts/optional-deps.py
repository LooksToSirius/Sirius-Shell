#!/usr/bin/env python3
"""Optional dependencies: offer, never force.

Two kinds, treated the same way by the installer:

- user-space tools (spicetify, pywalfox) install into the home
  directory from their official release, no password, nothing
  system-wide. Existing installs and existing themes are untouched:
  if the command already exists we do nothing at all.
- system packages install through the distro package manager, only
  after explicit consent, and the password is typed by the user in
  their own terminal. Sirius never sees it.

Usage:
  optional-deps.py status            JSON: present/missing per tool
  optional-deps.py plan              human list of what is missing
  optional-deps.py install-user      install missing user-space tools
  optional-deps.py system-command    print the package command (or empty)
"""
import json
import os
import platform
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

HOME = os.path.expanduser("~")
LOCAL_BIN = os.path.join(HOME, ".local/bin")

# cmd -> (feature, kind, packages per manager)
# kind "user": installs into HOME, no password.
# kind "system": distro package; None = no known package there.
CATALOG = {
    "spicetify": ("Sirius Editorial theme for Spotify", "user", {}),
    "pywalfox": ("dynamic Firefox/Zen theme", "user", {}),
    "nmcli": ("network and Wi-Fi tab", "system",
              {"pacman": ["networkmanager"], "dnf": ["NetworkManager"],
               "apt": ["network-manager"]}),
    "brightnessctl": ("brightness control", "system",
                      {"pacman": ["brightnessctl"], "dnf": ["brightnessctl"],
                       "apt": ["brightnessctl"]}),
    "hyprsunset": ("night mode", "system",
                   {"pacman": ["hyprsunset"], "dnf": None, "apt": None}),
    "zenity": ("folder picker and backup import", "system",
               {"pacman": ["zenity"], "dnf": ["zenity"], "apt": ["zenity"]}),
    "curl": ("weather and downloadable catalogs", "system",
             {"pacman": ["curl"], "dnf": ["curl"], "apt": ["curl"]}),
    "bluetoothctl": ("Bluetooth tab", "system",
                     {"pacman": ["bluez-utils"], "dnf": ["bluez"],
                      "apt": ["bluez"]}),
    "wl-copy": ("clipboard history and capture copy", "system",
                {"pacman": ["wl-clipboard"], "dnf": ["wl-clipboard"],
                 "apt": ["wl-clipboard"]}),
    "satty": ("screenshot annotation", "system",
              {"pacman": ["satty"], "dnf": None, "apt": None}),
    "wf-recorder": ("screen recording", "system",
                    {"pacman": ["wf-recorder"], "dnf": ["wf-recorder"],
                     "apt": ["wf-recorder"]}),
    "gsettings": ("GTK themes", "system",
                  {"pacman": ["glib2"], "dnf": ["glib2"],
                   "apt": ["libglib2.0-bin"]}),
    "xdg-mime": ("default apps", "system",
                 {"pacman": ["xdg-utils"], "dnf": ["xdg-utils"],
                  "apt": ["xdg-utils"]}),
    "systemd-inhibit": ("caffeine mode", "system",
                        {"pacman": ["systemd"], "dnf": ["systemd"],
                         "apt": ["systemd"]}),
    "pactl": ("audio sink information", "system",
              {"pacman": ["libpulse"], "dnf": ["pulseaudio-utils"],
               "apt": ["pulseaudio-utils"]}),
    "kitty": ("default terminal", "system",
              {"pacman": ["kitty"], "dnf": ["kitty"], "apt": ["kitty"]}),
    "fastfetch": ("terminal system summary", "system",
                  {"pacman": ["fastfetch"], "dnf": ["fastfetch"],
                   "apt": None}),
    "starship": ("terminal prompt", "system",
                 {"pacman": ["starship"], "dnf": None, "apt": None}),
    "fzf": ("terminal fuzzy finder", "system",
            {"pacman": ["fzf"], "dnf": ["fzf"], "apt": ["fzf"]}),
    "kdeconnect-cli": ("phone battery and file shelf to phone", "system",
                       {"pacman": ["kdeconnect"], "dnf": ["kde-connect"],
                        "apt": ["kdeconnect"]}),
    "upower": ("battery information", "system",
               {"pacman": ["upower"], "dnf": ["upower"], "apt": ["upower"]}),
    "notify-send": ("desktop notifications from scripts", "system",
                    {"pacman": ["libnotify"], "dnf": ["libnotify"],
                     "apt": ["libnotify-bin"]}),
    "fcitx5": ("Japanese/Chinese input methods", "system",
               {"pacman": ["fcitx5", "fcitx5-mozc", "fcitx5-rime",
                           "fcitx5-configtool"],
                "dnf": ["fcitx5", "fcitx5-mozc", "fcitx5-rime",
                        "fcitx5-configtool"],
                "apt": ["fcitx5", "fcitx5-mozc", "fcitx5-rime",
                        "fcitx5-config-qt"]}),
}


def present(cmd):
    path = os.environ.get("PATH", "") + os.pathsep + LOCAL_BIN \
        + os.pathsep + os.path.join(HOME, ".spicetify")
    return shutil.which(cmd, path=path) is not None


def manager():
    for name in ("pacman", "dnf", "apt-get"):
        if shutil.which(name):
            return "apt" if name == "apt-get" else name
    return None


def status():
    return {cmd: {"feature": feat, "kind": kind, "present": present(cmd)}
            for cmd, (feat, kind, _pkgs) in CATALOG.items()}


def missing(kind=None):
    return [cmd for cmd, (_f, k, _p) in CATALOG.items()
            if not present(cmd) and (kind is None or k == kind)]


def system_command():
    """Package command for missing system tools, or '' if none/unknown."""
    mgr = manager()
    if not mgr:
        return ""
    pkgs = []
    for cmd in missing("system"):
        for pkg in CATALOG[cmd][2].get(mgr) or []:
            if pkg not in pkgs:
                pkgs.append(pkg)
    if not pkgs:
        return ""
    if mgr == "pacman":
        return "sudo pacman -S --needed " + " ".join(pkgs)
    if mgr == "dnf":
        return "sudo dnf install " + " ".join(pkgs)
    return "sudo apt install " + " ".join(pkgs)


# ---------- user-space installs (no password) ----------

def install_spicetify():
    """Official release tarball into ~/.spicetify, linked in ~/.local/bin.

    Never touches an existing install or the user's themes/config:
    if spicetify already exists anywhere, this is a no-op.
    """
    if present("spicetify"):
        return "spicetify: already present, untouched"
    arch = {"x86_64": "amd64", "aarch64": "arm64"}.get(platform.machine())
    if not arch:
        return "spicetify: no official build for " + platform.machine()
    api = "https://api.github.com/repos/spicetify/cli/releases/latest"
    req = urllib.request.Request(api, headers={"User-Agent": "sirius-shell"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        release = json.load(resp)
    suffix = "-linux-%s.tar.gz" % arch
    asset = next((a for a in release.get("assets", [])
                  if a["name"].endswith(suffix)), None)
    if not asset:
        return "spicetify: release asset not found"
    dest = os.path.join(HOME, ".spicetify")
    os.makedirs(dest, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".tar.gz", delete=False) as tmp:
        tmp_path = tmp.name
        req = urllib.request.Request(asset["browser_download_url"],
                                     headers={"User-Agent": "sirius-shell"})
        with urllib.request.urlopen(req, timeout=120) as resp:
            shutil.copyfileobj(resp, tmp)
    try:
        with tarfile.open(tmp_path) as tar:
            tar.extractall(dest, filter="data")
    finally:
        os.unlink(tmp_path)
    exe = os.path.join(dest, "spicetify")
    if not os.path.isfile(exe):
        return "spicetify: binary missing after extract"
    os.chmod(exe, 0o755)
    os.makedirs(LOCAL_BIN, exist_ok=True)
    link = os.path.join(LOCAL_BIN, "spicetify")
    if not os.path.lexists(link):
        os.symlink(exe, link)
    return "spicetify: installed %s to ~/.spicetify (no password)" \
        % release.get("tag_name", "")


def install_pywalfox():
    if present("pywalfox"):
        return "pywalfox: already present, untouched"
    for tool in ("uv", "pipx"):
        if shutil.which(tool):
            args = [tool, "tool", "install", "pywalfox"] if tool == "uv" \
                else [tool, "install", "pywalfox"]
            r = subprocess.run(args, capture_output=True, text=True,
                               timeout=300)
            if r.returncode == 0 and present("pywalfox"):
                return "pywalfox: installed with %s (no password)" % tool
            return "pywalfox: %s failed: %s" % (tool, (r.stderr or "")[-200:])
    return "pywalfox: needs uv or pipx; skipped (browser theme stays off)"


def install_user():
    out = []
    for cmd, fn in (("spicetify", install_spicetify),
                    ("pywalfox", install_pywalfox)):
        if present(cmd):
            out.append(cmd + ": already present, untouched")
            continue
        try:
            out.append(fn())
        except Exception as exc:  # network down etc: degrade, never break
            out.append("%s: install failed (%s); feature stays off"
                       % (cmd, str(exc)[:160]))
    return out


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "status":
        print(json.dumps(status(), ensure_ascii=False, indent=1))
    elif cmd == "plan":
        for name in missing():
            feat, kind, _p = CATALOG[name]
            print("  %-16s %-7s %s" % (name, kind, feat))
    elif cmd == "install-user":
        for line in install_user():
            print(line)
    elif cmd == "system-command":
        print(system_command())
    else:
        print("usage: optional-deps.py status|plan|install-user|system-command",
              file=sys.stderr)
        sys.exit(2)
