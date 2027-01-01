#!/usr/bin/env python3
"""Sirius Shell updates: notice plus a button, never self-updating.

  update.py check [--force] [--notify]   JSON status, throttled 24h
  update.py apply                        download and install latest

Check compares the local VERSION with the latest GitHub release
(falling back to VERSION on main). With --notify it sends one
desktop notification per new version, then stays quiet.
Apply runs only when the user clicks Update in Settings: it
downloads the release tarball (or main), runs its install.sh with
--no-optional, which backs up the current install and preserves
config/settings.json. Nothing here runs on its own schedule.
"""
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.request

HOME = os.path.expanduser("~")
SHELL = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STATE = os.path.join(os.environ.get("XDG_STATE_HOME")
                     or os.path.join(HOME, ".local/state"),
                     "sirius-shell", "update.json")
REPO = "LooksToSirius/Sirius-Shell"
CHECK_EVERY = 24 * 3600


def local_version():
    try:
        return open(os.path.join(SHELL, "VERSION")).read().strip()
    except Exception:
        return "0.0.0"


def parse(v):
    parts = []
    for piece in str(v).lstrip("v").split("."):
        digits = "".join(c for c in piece if c.isdigit())
        parts.append(int(digits) if digits else 0)
    return tuple(parts + [0] * (3 - len(parts)))


def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": "sirius-shell"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        return json.load(resp)


def latest():
    """(version, tarball_url) from the latest release, else main."""
    try:
        rel = fetch_json("https://api.github.com/repos/%s/releases/latest"
                         % REPO)
        tag = rel.get("tag_name", "")
        if tag:
            return tag.lstrip("v"), rel.get("tarball_url", "")
    except Exception:
        pass
    req = urllib.request.Request(
        "https://raw.githubusercontent.com/%s/main/VERSION" % REPO,
        headers={"User-Agent": "sirius-shell"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        version = resp.read().decode().strip()
    return version, ("https://codeload.github.com/%s/tar.gz/refs/heads/main"
                     % REPO)


def load_state():
    try:
        return json.load(open(STATE))
    except Exception:
        return {}


def save_state(state):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f)
    os.replace(tmp, STATE)


def check(force=False, notify=False):
    state = load_state()
    now = time.time()
    if not force and state.get("checked_at", 0) > now - CHECK_EVERY \
            and state.get("latest"):
        result = {"current": local_version(), "latest": state["latest"],
                  "available": parse(state["latest"]) > parse(local_version()),
                  "cached": True}
    else:
        try:
            version, _url = latest()
        except Exception as exc:
            return {"current": local_version(), "latest": "",
                    "available": False, "error": str(exc)[:160]}
        state.update({"checked_at": now, "latest": version})
        save_state(state)
        result = {"current": local_version(), "latest": version,
                  "available": parse(version) > parse(local_version()),
                  "cached": False}
    if notify and result["available"] \
            and state.get("notified") != result["latest"]:
        state["notified"] = result["latest"]
        save_state(state)
        if shutil.which("notify-send"):
            subprocess.run(
                ["notify-send", "Sirius Shell",
                 "New version available: %s (Settings > General)"
                 % result["latest"]],
                capture_output=True, timeout=10)
        result["notified"] = True
    return result


def apply():
    """Explicit click only. Installer preserves settings.json."""
    version, url = latest()
    if parse(version) <= parse(local_version()):
        return {"ok": True, "updated": False, "current": local_version(),
                "latest": version}
    if not url:
        return {"ok": False, "error": "no download URL for %s" % version}
    with tempfile.TemporaryDirectory(prefix="sirius-update-") as tmp:
        tar_path = os.path.join(tmp, "sirius.tar.gz")
        req = urllib.request.Request(url,
                                     headers={"User-Agent": "sirius-shell"})
        with urllib.request.urlopen(req, timeout=180) as resp, \
                open(tar_path, "wb") as out:
            shutil.copyfileobj(resp, out)
        with tarfile.open(tar_path) as tar:
            tar.extractall(tmp, filter="data")
        roots = [os.path.join(tmp, d) for d in os.listdir(tmp)
                 if os.path.isfile(os.path.join(tmp, d, "install.sh"))]
        if not roots:
            return {"ok": False, "error": "install.sh not in download"}
        r = subprocess.run(["sh", os.path.join(roots[0], "install.sh"),
                            "--no-optional"],
                           capture_output=True, text=True, timeout=600)
        if r.returncode != 0:
            return {"ok": False, "error": (r.stdout + r.stderr)[-400:]}
    state = load_state()
    state.update({"checked_at": time.time(), "latest": version,
                  "notified": version})
    save_state(state)
    return {"ok": True, "updated": True, "current": version,
            "latest": version, "restart": True}


if __name__ == "__main__":
    args = sys.argv[1:]
    cmd = args[0] if args else "check"
    if cmd == "check":
        print(json.dumps(check(force="--force" in args,
                               notify="--notify" in args),
                         ensure_ascii=False))
    elif cmd == "apply":
        result = apply()
        print(json.dumps(result, ensure_ascii=False))
        sys.exit(0 if result.get("ok") else 1)
    else:
        print("usage: update.py check [--force] [--notify] | apply",
              file=sys.stderr)
        sys.exit(2)
