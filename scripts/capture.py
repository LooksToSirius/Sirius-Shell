#!/usr/bin/env python3
"""Captura de tela da Sirius Shell.

Uma fonte so para print, copia, anotacao e gravacao:
  capture.py status
  capture.py shot --mode full|region|window [--geometry "x,y WxH"]
                  [--dir PASTA] [--format png|jpeg|ppm]
                  [--copy|--no-copy] [--annotate]
  capture.py annotate --file ARQUIVO
  capture.py open --file ARQUIVO
  capture.py install --tool grim|wl-copy|satty|wf-recorder
  capture.py record [--dir PASTA] [--geometry "x,y WxH"] [--audio]

Saida sempre JSON (record emite uma linha ao iniciar e outra ao parar).
Sem grim, shot responde ok=false nomeando o que falta; nada falha calado.
A pasta padrao respeita XDG Pictures (user-dirs.dirs) + Screenshots;
--dir explicito e usado como esta (a UI guarda a escolha do usuario).
"""
import argparse
import json
import os
import re
import shlex
import shutil
import signal
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from sirius_i18n import tr
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
TOOLS = ("grim", "wl-copy", "satty", "wf-recorder", "xdg-open", "kitty")
PACKAGES = {"grim": "grim", "wl-copy": "wl-clipboard",
            "satty": "satty", "wf-recorder": "wf-recorder"}
MIMES = {"png": "image/png", "jpeg": "image/jpeg", "ppm": "image/x-portable-pixmap"}
GEOMETRY_RE = re.compile(r"^(-?\d+),(-?\d+) (\d+)x(\d+)$")


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False), flush=True)


def xdg_pictures():
    env = os.environ.get("XDG_PICTURES_DIR", "").strip()
    if env:
        return os.path.expandvars(os.path.expanduser(env))
    user_dirs = os.path.join(
        os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
        "user-dirs.dirs")
    try:
        with open(user_dirs, encoding="utf-8", errors="ignore") as fh:
            lines = fh.readlines()
        for line in lines:
            m = re.match(r'\s*XDG_PICTURES_DIR\s*=\s*"?([^"\n]+)"?\s*$', line)
            if m:
                return os.path.expandvars(os.path.expanduser(m.group(1)))
    except OSError:
        pass
    return os.path.join(HOME, "Pictures")


def resolve_dir(configured=""):
    configured = (configured or "").strip()
    if configured:
        return os.path.abspath(os.path.expandvars(os.path.expanduser(configured)))
    return os.path.join(xdg_pictures(), "Screenshots")


def tool_status(configured=""):
    return {"ok": True,
            "tools": {name: bool(shutil.which(name)) for name in TOOLS},
            "dir": resolve_dir(configured)}


def parse_geometry(text):
    m = GEOMETRY_RE.match((text or "").strip())
    if not m:
        return None
    x, y, w, h = (int(v) for v in m.groups())
    if w < 2 or h < 2:
        return None
    return x, y, w, h


def format_geometry(geom):
    return "%d,%d %dx%d" % geom


def active_window_geometry(run=subprocess.run):
    """Geometria da janela ativa via hyprctl; None fora do Hyprland."""
    if not shutil.which("hyprctl"):
        return None
    try:
        out = run(["hyprctl", "-j", "activewindow"], capture_output=True,
                  text=True, timeout=5)
        data = json.loads(out.stdout or "{}")
        at, size = data.get("at") or [], data.get("size") or []
        if len(at) == 2 and len(size) == 2:
            return parse_geometry("%d,%d %dx%d" % (at[0], at[1], size[0], size[1]))
    except Exception:
        return None
    return None


def unique_path(directory, prefix, ext, now=None):
    stamp = time.strftime("%Y-%m-%d_%H-%M-%S", time.localtime(now))
    path = os.path.join(directory, "%s-%s.%s" % (prefix, stamp, ext))
    n = 2
    while os.path.exists(path):
        path = os.path.join(directory, "%s-%s-%d.%s" % (prefix, stamp, n, ext))
        n += 1
    return path


def copy_image(path, fmt, popen=subprocess.Popen):
    if not shutil.which("wl-copy"):
        return False, "wl-copy"
    try:
        with open(path, "rb") as fh:
            proc = popen(["wl-copy", "--type", MIMES[fmt]], stdin=fh,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            # wl-copy pode ficar servindo a selecao; nao e erro.
            pass
        if proc.poll() not in (None, 0):
            return False, "wl-copy falhou"
        return True, ""
    except OSError as exc:
        return False, str(exc)


def annotate(path, popen=subprocess.Popen):
    if not shutil.which("satty"):
        return False, "satty"
    cmd = ["satty", "--filename", path, "--output-filename", path]
    if shutil.which("wl-copy"):
        cmd += ["--copy-command", "wl-copy"]
    try:
        popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
              start_new_session=True)
        return True, ""
    except OSError as exc:
        return False, str(exc)


def shot(args):
    if not shutil.which("grim"):
        emit({"ok": False, "missing": ["grim"],
              "error": "grim nao instalado"})
        return 1
    fmt = args.format if args.format in MIMES else "png"
    ext = "jpg" if fmt == "jpeg" else fmt
    geom = parse_geometry(args.geometry) if args.geometry else None
    if args.mode == "region" and geom is None:
        emit({"ok": False, "error": "geometria de regiao invalida"})
        return 1
    if args.mode == "window" and geom is None:
        geom = active_window_geometry()
        if geom is None:
            emit({"ok": False, "error": "nenhuma janela ativa encontrada"})
            return 1
    directory = resolve_dir(args.dir)
    try:
        os.makedirs(directory, exist_ok=True)
    except OSError as exc:
        emit({"ok": False, "error": "pasta de destino: %s" % exc})
        return 1
    path = unique_path(directory, "captura", ext)
    cmd = ["grim", "-t", fmt]
    if geom is not None:
        cmd += ["-g", format_geometry(geom)]
    cmd.append(path)
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired) as exc:
        emit({"ok": False, "error": "grim: %s" % exc})
        return 1
    if out.returncode != 0 or not os.path.isfile(path):
        emit({"ok": False,
              "error": (out.stderr or out.stdout or "grim falhou").strip()[:300]})
        return 1
    copied, copy_error = (False, "")
    if args.copy:
        copied, copy_error = copy_image(path, fmt)
    annotated, annotate_missing = (False, "")
    if args.annotate:
        annotated, annotate_missing = annotate(path)
    emit({"ok": True, "path": path, "dir": directory, "mode": args.mode,
          "geometry": format_geometry(geom) if geom else "",
          "copied": copied, "copyError": copy_error,
          "annotated": annotated, "annotateMissing": annotate_missing})
    return 0


def open_file(path):
    if not os.path.isfile(path):
        emit({"ok": False, "error": "arquivo nao existe"})
        return 1
    if not shutil.which("xdg-open"):
        emit({"ok": False, "missing": ["xdg-open"],
              "error": "xdg-open nao instalado"})
        return 1
    subprocess.Popen(["xdg-open", path], stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)
    emit({"ok": True, "path": path})
    return 0


def install(tool):
    package = PACKAGES.get(tool)
    if not package:
        emit({"ok": False, "error": "ferramenta desconhecida: %s" % tool})
        return 1
    if shutil.which(tool):
        emit({"ok": True, "tool": tool, "already": True})
        return 0
    if not shutil.which("kitty"):
        emit({"ok": False, "missing": ["kitty"],
              "error": "instale com: sudo pacman -S %s" % package})
        return 1
    # Mesmo esquema dos terminais/navegadores: Kitty abre com o pacman e
    # o usuario digita a senha; a Sirius nunca ve a senha.
    script = ("echo %s; sudo pacman -S --needed %s; "
              "echo; echo %s; sleep 20"
              % (shlex.quote(tr("Sirius: instalar ") + tool), package,
                 shlex.quote(tr("Pode fechar esta janela."))))
    subprocess.Popen(["kitty", "--title", tr("Sirius: instalar ") + tool,
                      "-e", "sh", "-c", script],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)
    emit({"ok": True, "tool": tool, "package": package, "pacman": True})
    return 0


def record(args):
    if not shutil.which("wf-recorder"):
        emit({"ok": False, "missing": ["wf-recorder"],
              "error": "wf-recorder nao instalado"})
        return 1
    geom = parse_geometry(args.geometry) if args.geometry else None
    if args.geometry and geom is None:
        emit({"ok": False, "error": "geometria de regiao invalida"})
        return 1
    directory = resolve_dir(args.dir)
    try:
        os.makedirs(directory, exist_ok=True)
    except OSError as exc:
        emit({"ok": False, "error": "pasta de destino: %s" % exc})
        return 1
    path = unique_path(directory, "gravacao", "mp4")
    cmd = ["wf-recorder", "-y", "-f", path]
    if geom is not None:
        cmd += ["-g", format_geometry(geom)]
    if args.audio:
        cmd.append("-a")
    proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL,
                            stderr=subprocess.PIPE, text=True)

    def forward(_signum, _frame):
        if proc.poll() is None:
            proc.send_signal(signal.SIGINT)

    signal.signal(signal.SIGINT, forward)
    signal.signal(signal.SIGTERM, forward)
    emit({"ok": True, "recording": True, "path": path, "pid": proc.pid})
    _out, err = proc.communicate()
    ok = os.path.isfile(path) and os.path.getsize(path) > 0
    emit({"ok": ok, "recording": False, "path": path,
          "error": "" if ok else (err or "wf-recorder falhou").strip()[-300:]})
    return 0 if ok else 1


def main(argv=None):
    parser = argparse.ArgumentParser(prog="capture.py")
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("status")
    p.add_argument("--dir", default="")
    p = sub.add_parser("shot")
    p.add_argument("--mode", choices=("full", "region", "window"),
                   default="full")
    p.add_argument("--geometry", default="")
    p.add_argument("--dir", default="")
    p.add_argument("--format", choices=tuple(MIMES), default="png")
    p.add_argument("--copy", dest="copy", action="store_true", default=True)
    p.add_argument("--no-copy", dest="copy", action="store_false")
    p.add_argument("--annotate", action="store_true")
    p = sub.add_parser("annotate")
    p.add_argument("--file", required=True)
    p = sub.add_parser("open")
    p.add_argument("--file", required=True)
    p = sub.add_parser("install")
    p.add_argument("--tool", required=True)
    p = sub.add_parser("record")
    p.add_argument("--dir", default="")
    p.add_argument("--geometry", default="")
    p.add_argument("--audio", action="store_true")
    args = parser.parse_args(argv)
    if args.cmd == "status":
        emit(tool_status(args.dir))
        return 0
    if args.cmd == "shot":
        return shot(args)
    if args.cmd == "annotate":
        ok, missing = annotate(args.file)
        emit({"ok": ok, "path": args.file, "missing": [missing] if missing else []})
        return 0 if ok else 1
    if args.cmd == "open":
        return open_file(args.file)
    if args.cmd == "install":
        return install(args.tool)
    if args.cmd == "record":
        return record(args)
    return 2


if __name__ == "__main__":
    sys.exit(main())
