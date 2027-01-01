#!/usr/bin/env python3
"""Metodo de entrada (IME) da Sirius Shell: fcitx5 + Mozc/Rime.

Japones e chines nao sao layouts XKB: sem IME, "jp" so muda pontuacao
(sem kana) e "cn" digita identico ao "us" (sem hanzi). Por isso eles
sairam da lista de layouts (Configuracoes/Welcome) e vivem aqui:

  ime.py status   -> JSON {installed:{fcitx5,mozc,rime,configtool},
                           running, enabled, missing, sessionEnv, ...}
  ime.py install  -> abre o terminal do usuario com
                     sudo pacman -S --needed fcitx5 fcitx5-mozc
                     fcitx5-rime fcitx5-configtool
                     (a Sirius nunca ve a senha; abrir o terminal NAO
                     significa instalado -- confira com status)
  ime.py enable   -> grava HYPR_DIR/sirius-ime.lua (hl.env GTK_IM_MODULE
                     etc. + autostart fcitx5 no hyprland.start) e o
                     require dele no windowrules.lua, igual ao
                     sirius-managed do system.py. Recusa se o fcitx5
                     nao estiver instalado.
  ime.py disable  -> reversivel: remove o require e apaga o
                     sirius-ime.lua. Nao desinstala pacote nenhum.

Estado honesto: enable/disable valem pra PROXIMA sessao (env nao entra
em app ja aberto); status separa instalado / rodando agora / ativado
pela Sirius, sem fingir que um implica o outro. "enabled" so olha o
arquivo gerenciado da Sirius -- fcitx5 configurado a mao pelo usuario
aparece em running/sessionEnv, nao como enabled.
"""
import json
import os
import shlex
import shutil
import subprocess
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from sirius_i18n import tr
import sys

HOME = os.path.expanduser("~")
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config/settings.json")
BACKUP = os.path.join(HOME, "rice-backup/sirius-settings-20261229")

PACKAGES = ("fcitx5", "fcitx5-mozc", "fcitx5-rime", "fcitx5-configtool")
# chave do status -> pacote pacman
PACKAGE_OF = {"fcitx5": "fcitx5", "mozc": "fcitx5-mozc",
              "rime": "fcitx5-rime", "configtool": "fcitx5-configtool"}
# Sem pacman (ou pra conferir fora do Arch): binario/arquivo que o
# pacote instala. Mozc/Rime sao addons, nao tem binario proprio.
FILES = {
    "fcitx5": (),
    "mozc": ("/usr/share/fcitx5/addon/mozc.conf",
             "/usr/lib/fcitx5/libmozc.so", "/usr/lib/mozc/mozc_server"),
    "rime": ("/usr/share/fcitx5/addon/rime.conf",
             "/usr/lib/fcitx5/librime.so"),
    "configtool": (),
}
BINARIES = {"fcitx5": "fcitx5", "mozc": None, "rime": None,
            "configtool": "fcitx5-configtool"}
ENV_VARS = (("GTK_IM_MODULE", "fcitx"), ("QT_IM_MODULE", "fcitx"),
            ("XMODIFIERS", "@im=fcitx"), ("SDL_IM_MODULE", "fcitx"),
            # GLFW fala o protocolo ibus; e assim que o fcitx5 atende
            # apps GLFW (recomendacao do proprio fcitx5).
            ("GLFW_IM_MODULE", "ibus"))
REQUIRE_LINE = 'require("sirius-ime")'
REQUIRE_COMMENT = "-- Sirius Shell: metodo de entrada (fcitx5)"


def _config_dir(env, dotfiles_rel, xdg_rel):
    """Mesma resolucao do system.py: env > ~/.dotfiles > XDG."""
    if os.environ.get(env):
        return os.path.expanduser(os.environ[env])
    dot = os.path.join(HOME, ".dotfiles", dotfiles_rel)
    if os.path.isdir(dot):
        return dot
    xdg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    return os.path.join(xdg, xdg_rel)


def hypr_dir():
    return _config_dir("SIRIUS_HYPR_DIR", "hypr", "hypr")


def managed_path(directory=None):
    return os.path.join(directory or hypr_dir(), "sirius-ime.lua")


def managed_content():
    lines = ["-- Gerado pela Sirius Shell (metodo de entrada / fcitx5).",
             "-- Nao editar a mao: desativar em Configuracoes -> Teclado",
             "-- remove este arquivo e o require dele."]
    lines += ['hl.env("%s", "%s")' % kv for kv in ENV_VARS]
    lines += ["hl.on(\"hyprland.start\", function()",
              "    hl.exec_cmd(\"fcitx5 -d\")",
              "end)"]
    return "\n".join(lines) + "\n"


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False), flush=True)


def _pacman_installed(package, run=subprocess.run):
    try:
        return run(["pacman", "-Qq", package], capture_output=True,
                   text=True, timeout=10).returncode == 0
    except Exception:
        return False


def installed(which=shutil.which, exists=os.path.exists,
              run=subprocess.run):
    """{fcitx5,mozc,rime,configtool: bool}. Pacman manda quando existe;
    sem pacman, binario/arquivo do addon. Nunca chuta True."""
    has_pacman = bool(which("pacman"))
    out = {}
    for key, package in PACKAGE_OF.items():
        if has_pacman:
            out[key] = _pacman_installed(package, run)
        else:
            binary = BINARIES[key]
            out[key] = bool((binary and which(binary))
                            or any(exists(p) for p in FILES[key]))
    return out


def running(proc_root="/proc"):
    """fcitx5 rodando agora (comm exato em /proc, sem pgrep)."""
    try:
        pids = os.listdir(proc_root)
    except OSError:
        return False
    for pid in pids:
        if not pid.isdigit():
            continue
        try:
            with open(os.path.join(proc_root, pid, "comm"),
                      encoding="utf-8", errors="ignore") as fh:
                if fh.read().strip() == "fcitx5":
                    return True
        except OSError:
            continue
    return False


def enabled(directory=None):
    """Ativado PELA SIRIUS: arquivo gerenciado com o conteudo esperado
    E require presente. Arquivo orfao/sem require nao conta."""
    directory = directory or hypr_dir()
    try:
        with open(managed_path(directory), encoding="utf-8") as fh:
            if fh.read() != managed_content():
                return False
        with open(os.path.join(directory, "windowrules.lua"),
                  encoding="utf-8") as fh:
            return REQUIRE_LINE in fh.read()
    except OSError:
        return False


def status(directory=None, **kw):
    inst = installed(**kw) if kw else installed()
    return {
        "ok": True,
        "installed": inst,
        "missing": [PACKAGE_OF[k] for k in PACKAGE_OF if not inst[k]],
        "running": running(),
        "enabled": enabled(directory),
        "packages": list(PACKAGES),
        "managedFile": managed_path(directory),
        # Env da sessao ATUAL: mostra se ja vale agora ou so na proxima.
        "sessionEnv": {k: os.environ.get(k) for k, _ in ENV_VARS},
    }


def _backup(path):
    if not os.path.exists(path):
        return
    os.makedirs(BACKUP, exist_ok=True)
    dst = os.path.join(BACKUP, path.replace(HOME + "/", "").replace("/", "_"))
    if not os.path.exists(dst):
        shutil.copy2(path, dst)


def enable(directory=None, inst=None):
    directory = directory or hypr_dir()
    inst = installed() if inst is None else inst
    if not inst.get("fcitx5"):
        # Env apontando pra IM inexistente so quebra digitacao: recusa
        # sem escrever nada.
        return {"ok": False, "error": "not-installed",
                "missing": [PACKAGE_OF[k] for k in PACKAGE_OF
                            if not inst.get(k)]}
    os.makedirs(directory, exist_ok=True)
    managed = managed_path(directory)
    wr = os.path.join(directory, "windowrules.lua")
    _backup(wr)
    _backup(managed)
    # Arquivo primeiro, require depois: nunca require sem arquivo.
    with open(managed, "w", encoding="utf-8") as fh:
        fh.write(managed_content())
    txt = ""
    if os.path.exists(wr):
        with open(wr, encoding="utf-8") as fh:
            txt = fh.read()
    if REQUIRE_LINE not in txt:
        with open(wr, "a", encoding="utf-8") as fh:
            fh.write("\n%s\n%s\n" % (REQUIRE_COMMENT, REQUIRE_LINE))
    return {"ok": True, "enabled": True, "restartRequired": True,
            "managedFile": managed}


def disable(directory=None):
    directory = directory or hypr_dir()
    managed = managed_path(directory)
    wr = os.path.join(directory, "windowrules.lua")
    _backup(wr)
    # Require primeiro, arquivo depois (mesma razao do enable).
    if os.path.exists(wr):
        with open(wr, encoding="utf-8") as fh:
            lines = fh.read().splitlines()
        kept = [l for l in lines
                if l.strip() not in (REQUIRE_LINE, REQUIRE_COMMENT)]
        if kept != lines:
            with open(wr, "w", encoding="utf-8") as fh:
                fh.write("\n".join(kept) + ("\n" if kept else ""))
    if os.path.exists(managed):
        os.remove(managed)
    return {"ok": True, "enabled": False, "restartRequired": True,
            "managedFile": managed}


def terminal_command(which=shutil.which, environ=None):
    """Terminal do usuario pra abrir o pacman: o configurado na Sirius
    (sysTermEmulator), $TERMINAL, depois os comuns. None = nenhum."""
    environ = os.environ if environ is None else environ
    candidates = []
    try:
        with open(SETTINGS, encoding="utf-8") as fh:
            candidates.append(str(json.load(fh).get("sysTermEmulator", "")))
    except Exception:
        pass
    candidates += [environ.get("TERMINAL", ""), "kitty", "alacritty",
                   "foot", "wezterm", "ghostty", "xterm"]
    for cand in candidates:
        cand = os.path.basename((cand or "").strip())
        if cand and which(cand):
            return cand
    return None


def install(which=shutil.which, popen=subprocess.Popen, inst=None):
    inst = installed(which=which) if inst is None else inst
    missing = [PACKAGE_OF[k] for k in PACKAGE_OF if not inst.get(k)]
    command = "sudo pacman -S --needed " + " ".join(PACKAGES)
    if not missing:
        return {"ok": True, "already": True, "packages": list(PACKAGES)}
    if not which("pacman"):
        return {"ok": False, "error": "no-pacman", "missing": missing,
                "command": command}
    terminal = terminal_command(which=which)
    if not terminal:
        return {"ok": False, "error": "no-terminal", "missing": missing,
                "command": command}
    # Mesmo esquema do capture.py: terminal abre com o pacman e o
    # usuario digita a senha; a Sirius nunca ve a senha.
    script = ("echo %s; "
              "%s; echo; echo %s; sleep 20"
              % (shlex.quote(tr("Sirius: instalar metodo de entrada (fcitx5)")),
                 command, shlex.quote(tr("Pode fechar esta janela."))))
    # -e nao e universal: wezterm quer "start --", foot quer o comando direto.
    argv = {"wezterm": [terminal, "start", "--", "sh", "-c", script],
            "foot": [terminal, "sh", "-c", script]}.get(
                terminal, [terminal, "-e", "sh", "-c", script])
    try:
        popen(argv,
              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
              start_new_session=True)
    except OSError as exc:
        return {"ok": False, "error": "no-terminal", "missing": missing,
                "command": command, "detail": str(exc)}
    # ok = terminal aberto, NAO instalado. Quem confirma e o status.
    return {"ok": True, "pacman": True, "terminal": terminal,
            "missing": missing, "packages": list(PACKAGES)}


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if not argv or argv[0] not in ("status", "install", "enable", "disable"):
        emit({"ok": False, "error": "uso: ime.py status|install|enable|disable"})
        return 2
    cmd = argv[0]
    if cmd == "status":
        emit(status())
        return 0
    result = {"install": install, "enable": enable,
              "disable": disable}[cmd]()
    if cmd in ("enable", "disable") and result.get("ok"):
        result = {**status(), **result}
    emit(result)
    return 0 if result.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main())
