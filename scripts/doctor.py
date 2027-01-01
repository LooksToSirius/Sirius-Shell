#!/usr/bin/env python3
"""Doctor da Sirius Shell: diagnostico legivel, sem corrigir nada.

Checa dependencias obrigatorias e opcionais, versoes, fontes, sessao
Hyprland, settings.json valido e instancia unica da shell. Com --fix,
cria apenas os diretorios de estado que faltam (nada alem disso).
Saida 0 se o obrigatorio esta presente, 1 se falta algo obrigatorio.
"""
import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import qt_guard
from sirius_i18n import tr


def line(label, text):
    print("  " + label.ljust(8) + text)

HOME = os.path.expanduser("~")
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config", "settings.json")
STATE_DIR = os.path.join(
    os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local/state"),
    "sirius-shell")

REQUIRED = ["Hyprland", "qs", "matugen", "cava", "ffmpeg", "pw-record",
            "python3", "grim"]
OPTIONAL = ["nmcli", "brightnessctl", "hyprsunset", "zenity", "curl",
            "pywalfox", "spicetify", "bluetoothctl", "wl-copy", "kitty",
            "satty", "wf-recorder", "fastfetch", "starship", "fzf",
            "kdeconnect-cli", "upower", "notify-send", "fcitx5"]
# Embutidas em assets/fonts (FontLoader no shell.qml): nao dependem
# de pacote da distro. So o CJK segue sendo fonte do sistema.
EMBEDDED_FONTS = {
    "Lexend": "Lexend.ttf",
    "JetBrainsMono Nerd Font": "JetBrainsMonoNerdFont-Regular.ttf",
    "Material Symbols Outlined": "MaterialSymbolsOutlined-Regular.ttf",
}
FONTS = ["Noto Sans CJK"]


def version_of(cmd):
    for flag in ("--version", "-version", "version"):
        try:
            out = subprocess.run([cmd, flag], capture_output=True,
                                 text=True, timeout=5)
        except Exception:
            return ""
        text = (out.stdout or out.stderr or "").strip().splitlines()
        if text and out.returncode == 0:
            return text[0][:100]
    return ""


def check_commands(names, required):
    missing = []
    for name in names:
        # ~/.local/bin entra na busca: matugen user-local mora la e
        # o PATH nao interativo nao o inclui (doctor acusava falta
        # com a ferramenta instalada e em uso).
        search = os.environ.get("PATH", "") + os.pathsep + os.path.expanduser("~/.local/bin")
        path = shutil.which(name, path=search)
        if path:
            ver = version_of(path)
            line("ok", name + (f" — {ver}" if ver else ""))
        else:
            line(tr("FALTA"), name)
            if required:
                missing.append(name)
    return missing


def check_fonts():
    missing = []
    fonts_dir = os.path.join(SHELL_DIR, "assets", "fonts")
    for family, filename in EMBEDDED_FONTS.items():
        path = os.path.join(fonts_dir, filename)
        if os.path.isfile(path) and os.path.getsize(path) > 10000:
            line("ok", tr("fonte {family} (embutida)").format(family=family))
        else:
            line(tr("FALTA"), tr("fonte {family} (assets/fonts/{filename})").format(family=family, filename=filename))
            missing.append(family)
    fc = shutil.which("fc-list")
    if not fc:
        line("?", tr("fc-list ausente; fonte CJK nao verificada"))
        return missing
    try:
        listing = subprocess.run([fc], capture_output=True, text=True,
                                 timeout=10).stdout
    except Exception:
        listing = ""
    for font in FONTS:
        found = font.lower() in listing.lower()
        line("ok" if found else tr("FALTA"), tr("fonte {font}").format(font=font))
        if not found:
            missing.append(font)
    if missing:
        print("          " + tr("fonte embutida faltando = icones viram caixinha; sem Noto Sans CJK o japones/mandarim vira tofu; ver DEPENDENCIES.md, secao Fontes"))
    return missing


def check_settings():
    if not os.path.exists(SETTINGS):
        line("ok", tr("settings.json ausente (primeira execucao nasce em ingles, com boas-vindas)"))
        return
    try:
        data = json.load(open(SETTINGS, encoding="utf-8"))
    except Exception as exc:
        line(tr("ERRO"), tr("settings.json invalido: {exc}").format(exc=exc))
        return
    line("ok", tr("settings.json valido ({count} chaves, idioma={language}, welcomeDone={welcomeDone})").format(count=len(data), language=data.get('language', 'en'), welcomeDone=data.get('welcomeDone', False)))


def check_session_and_instance():
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        line("ok", tr("sessao Hyprland detectada"))
    else:
        line(tr("aviso"), tr("sem HYPRLAND_INSTANCE_SIGNATURE (fora de uma sessao Hyprland?)"))
    try:
        out = subprocess.run(["pgrep", "-fc", "qs.*sirius-shell"],
                             capture_output=True, text=True,
                             timeout=5).stdout.strip()
        count = int(out or 0)
    except Exception:
        count = -1
    if count == 1:
        line("ok", tr("uma instancia da Sirius rodando"))
    elif count == 0:
        line(tr("aviso"), tr("nenhuma instancia da Sirius rodando (suba com: qs -n -c sirius-shell)"))
    elif count > 1:
        line(tr("ERRO"), tr("{count} instancias da Sirius rodando; mate as extras, uma so deve viver").format(count=count))
    else:
        line("?", tr("nao deu para contar instancias (pgrep)"))


def main():
    fix = "--fix" in sys.argv[1:]
    print("Sirius Shell — doctor")
    print(f"Shell: {SHELL_DIR}")
    installed = os.path.join(
        os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
        "quickshell", "sirius-shell")
    if os.path.abspath(SHELL_DIR) != os.path.abspath(installed):
        line(tr("aviso"), tr("doctor rodando fora da instalacao ({installed}); o settings.json conferido e o de {shell_dir}").format(installed=installed, shell_dir=SHELL_DIR))
    print(tr("Dependencias obrigatorias:"))
    missing = check_commands(REQUIRED, required=True)
    print(tr("Dependencias opcionais:"))
    check_commands(OPTIONAL, required=False)
    print(tr("Fontes:"))
    missing_fonts = check_fonts()
    print(tr("Configuracao e sessao:"))
    check_settings()
    check_session_and_instance()
    print("Qt/Quickshell:")
    qt_state = qt_guard.check()
    if qt_state["mismatch"]:
        line(tr("ERRO"), tr('Quickshell compilado contra Qt {built}, sistema em Qt {system}: reload quebra ("Singleton is not a type")').format(built=qt_state['builtQt'], system=qt_state['systemQt']))
        print("          " + tr("acao: {action} (ver DEPENDENCIES.md, prevencao Qt/Quickshell)").format(action=qt_state['action']))
        missing.append(tr("quickshell (rebuild contra o Qt atual)"))
    else:
        extra = tr(" — Qt do sistema {system}").format(system=qt_state['systemQt']) \
            if qt_state["systemQt"] else ""
        line("ok", tr("sem desencontro Qt/Quickshell detectado") + extra)
    if fix:
        os.makedirs(STATE_DIR, exist_ok=True)
        print(tr("--fix: diretorio de estado garantido em {state_dir}").format(state_dir=STATE_DIR))
    if missing_fonts:
        print(tr("Aviso: fontes faltando degradam a interface: {fonts}").format(fonts=", ".join(missing_fonts)))
    if missing:
        print(tr("Resultado: faltam dependencias obrigatorias: {missing}").format(missing=", ".join(missing)))
        return 1
    print(tr("Resultado: obrigatorio presente."))
    return 0


if __name__ == "__main__":
    sys.exit(main())
