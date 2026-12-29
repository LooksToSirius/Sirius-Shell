#!/usr/bin/env python3
"""Guarda Qt/Quickshell: detecta desencontro de versao e avisa.

O Quickshell e compilado contra uma versao exata de Qt. Quando o
sistema atualiza o Qt (ex.: 6.12.0 -> 6.12.1) sem recompilar o
Quickshell, ele avisa no log:

  WARN: Quickshell was built against Qt 6.12.0 but the system has
  updated to Qt 6.12.1 without rebuilding the package...

e o reload da shell quebra ("Singleton is not a type"). Este script
detecta esse aviso (saida de `qs --version` e/ou log da shell),
compara com o Qt do sistema e diz a acao: recompilar o Quickshell.
Nunca recompila sozinho: rebuild pede senha, e senha e do usuario.

Uso:
  qt_guard.py check [--log CAMINHO] [--json] [--notify]
Saida: 0 sem desencontro (ou sem evidencia), 2 com desencontro.
--notify manda notify-send uma vez por par (compilado, sistema);
o watchdog chama assim a cada subida sem spammar.
"""
import json
import os
import re
import shutil
import subprocess
import sys

SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config", "settings.json")
STATE_DIR = os.path.join(
    os.environ.get("XDG_STATE_HOME")
    or os.path.expanduser("~/.local/state"), "sirius-shell")
NOTIFIED = os.path.join(STATE_DIR, "qt-guard-notified")
DEFAULT_LOG = "/tmp/sirius-shell.log"

WARN_RE = re.compile(
    r"built against Qt ([\d.]+) but the system has updated to "
    r"Qt ([\d.]+)")
VERSION_RE = re.compile(r"(\d+\.\d+\.\d+)")

# Notificacao nos 8 idiomas da shell (pt-BR e a fonte).
MESSAGES = {
    "pt-BR": ("Quickshell compilado contra Qt {built}, sistema em "
              "Qt {system}. O reload pode quebrar; recompile: "
              "{action}"),
    "en": ("Quickshell built against Qt {built}, system on Qt "
           "{system}. Reload may break; rebuild it: {action}"),
    "es": ("Quickshell compilado contra Qt {built}, sistema en Qt "
           "{system}. La recarga puede fallar; recompila: {action}"),
    "fr": ("Quickshell compilé contre Qt {built}, système en Qt "
           "{system}. Le rechargement peut casser ; recompilez : "
           "{action}"),
    "de": ("Quickshell gegen Qt {built} gebaut, System auf Qt "
           "{system}. Reload kann brechen; neu bauen: {action}"),
    "it": ("Quickshell compilato contro Qt {built}, sistema su Qt "
           "{system}. Il reload può rompersi; ricompila: {action}"),
    "ja": ("Quickshell は Qt {built} 向けにビルドされ、システムは "
           "Qt {system} です。再読み込みが壊れる可能性があり"
           "ます。再ビルド: {action}"),
    "zh": ("Quickshell 针对 Qt {built} 编译，系统为 Qt {system}。"
           "重新加载可能失败；请重新编译：{action}"),
}


def parse_warn(text):
    """Ultimo aviso de desencontro no texto -> (built, system)."""
    found = WARN_RE.findall(text or "")
    return found[-1] if found else None


def system_qt(run=subprocess.run):
    """Versao do Qt instalado, sem depender do qs."""
    for cmd in (["qtpaths6", "--qt-version"],
                ["qtpaths", "--qt-version"],
                ["qmake6", "-query", "QT_VERSION"],
                ["qmake", "-query", "QT_VERSION"]):
        if not shutil.which(cmd[0]):
            continue
        try:
            out = run(cmd, capture_output=True, text=True, timeout=5)
        except Exception:
            continue
        m = VERSION_RE.search((out.stdout or "") + (out.stderr or ""))
        if m:
            return m.group(1)
    return ""


def qs_warn(run=subprocess.run):
    """Aviso emitido pelo proprio qs (stderr do --version)."""
    if not shutil.which("qs"):
        return None
    try:
        out = run(["qs", "--version"], capture_output=True, text=True,
                  timeout=10)
    except Exception:
        return None
    return parse_warn((out.stdout or "") + (out.stderr or ""))


def log_warn(path=DEFAULT_LOG):
    """Aviso no fim do log da shell (ultimos 256 KiB)."""
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            f.seek(max(0, f.tell() - 262144))
            text = f.read().decode("utf-8", "replace")
    except OSError:
        return None
    return parse_warn(text)


def rebuild_action(which=shutil.which):
    """Comando de rebuild pro gerenciador presente (usuario roda)."""
    if which("yay"):
        return "yay -S --rebuild quickshell"
    if which("paru"):
        return "paru -S --rebuild quickshell"
    if which("dnf"):
        return "sudo dnf reinstall quickshell"
    if which("pacman"):
        return "sudo pacman -S quickshell"
    return "reinstale/recompile o quickshell"


def check(log=DEFAULT_LOG, run=subprocess.run, which=shutil.which):
    """Estado honesto: mismatch so com evidencia do aviso do qs."""
    warn = qs_warn(run) or log_warn(log)
    sys_qt = system_qt(run)
    if warn:
        built, system = warn
        return {"ok": False, "mismatch": True, "builtQt": built,
                "systemQt": system or sys_qt,
                "action": rebuild_action(which)}
    return {"ok": True, "mismatch": False, "builtQt": "",
            "systemQt": sys_qt, "action": ""}


def language():
    try:
        with open(SETTINGS, encoding="utf-8") as f:
            lang = json.load(f).get("language", "en")
    except Exception:
        lang = "en"
    return lang if lang in MESSAGES else "en"


def notify(state, run=subprocess.run):
    """notify-send uma vez por par de versoes; limpa quando sara."""
    if not state["mismatch"]:
        try:
            os.remove(NOTIFIED)
        except OSError:
            pass
        return False
    pair = f"{state['builtQt']}->{state['systemQt']}"
    try:
        with open(NOTIFIED, encoding="utf-8") as f:
            if f.read().strip() == pair:
                return False
    except OSError:
        pass
    body = MESSAGES[language()].format(
        built=state["builtQt"], system=state["systemQt"],
        action=state["action"])
    if shutil.which("notify-send"):
        try:
            run(["notify-send", "-u", "critical", "Sirius Shell",
                 body], capture_output=True, text=True, timeout=5)
        except Exception:
            pass
    os.makedirs(STATE_DIR, exist_ok=True)
    with open(NOTIFIED, "w", encoding="utf-8") as f:
        f.write(pair + "\n")
    return True


def main(argv):
    if not argv or argv[0] != "check":
        print(__doc__)
        return 0
    log = DEFAULT_LOG
    if "--log" in argv:
        log = argv[argv.index("--log") + 1]
    state = check(log=log)
    if "--notify" in argv:
        notify(state)
    if "--json" in argv:
        print(json.dumps(state, ensure_ascii=False))
    elif state["mismatch"]:
        print(f"ERRO    Quickshell compilado contra Qt "
              f"{state['builtQt']}, sistema em Qt "
              f"{state['systemQt']}: reload pode quebrar "
              f"(\"Singleton is not a type\"). Recompile: "
              f"{state['action']}")
    else:
        extra = f" (Qt do sistema: {state['systemQt']})" \
            if state["systemQt"] else ""
        print(f"ok      sem desencontro Qt/Quickshell detectado{extra}")
    return 2 if state["mismatch"] else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
