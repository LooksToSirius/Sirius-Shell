#!/bin/sh
# Sirius Shell - instalador da beta fechada.
# Idempotente e reversivel: backup do que existir, settings.json de
# quem ja usa e preservado, nenhum pacote de sistema e instalado e
# nenhuma senha e pedida. So verifica dependencias e lista as faltantes.
# Uso: ./install.sh [--dry-run] | ./install.sh --uninstall [--dry-run]
set -eu

SRC=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
CONFIG_HOME=${XDG_CONFIG_HOME:-"$HOME/.config"}
DEST="$CONFIG_HOME/quickshell/sirius-shell"
DRY=0
UNINSTALL=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY=1 ;;
        --uninstall) UNINSTALL=1 ;;
        -h|--help)
            echo "Uso: $0 [--dry-run] | $0 --uninstall [--dry-run]"
            exit 0 ;;
        *) echo "argumento desconhecido: $arg" >&2; exit 2 ;;
    esac
done

say() { printf '%s\n' "$*"; }
run() {
    if [ "$DRY" = 1 ]; then say "[dry-run] $*"; else "$@"; fi
}
stamp() { date +%Y%m%d-%H%M%S; }

check_deps() {
    missing=""
    for cmd in Hyprland qs matugen cava ffmpeg pw-record python3; do
        command -v "$cmd" >/dev/null 2>&1 || missing="$missing $cmd"
    done
    if [ -n "$missing" ]; then
        say "ATENCAO: dependencias obrigatorias faltando:$missing"
        say "A instalacao continua, mas a shell pode nao subir completa sem elas."
        say "Veja DEPENDENCIES.md; este instalador nao instala pacote do sistema."
    else
        say "Dependencias obrigatorias presentes."
    fi
    optional=""
    for cmd in nmcli brightnessctl hyprsunset zenity curl pywalfox spicetify; do
        command -v "$cmd" >/dev/null 2>&1 || optional="$optional $cmd"
    done
    [ -z "$optional" ] || say "Opcionais ausentes (recursos degradam sozinhos):$optional"
    # Fontes da interface/ícones viajam embutidas (assets/fonts);
    # sem elas os ícones viram caixinha em distro sem os pacotes.
    fonts_missing=""
    for f in Lexend.ttf JetBrainsMonoNerdFont-Regular.ttf \
             JetBrainsMonoNerdFont-Bold.ttf \
             MaterialSymbolsOutlined-Regular.ttf; do
        [ -f "$SRC/assets/fonts/$f" ] || fonts_missing="$fonts_missing $f"
    done
    if [ -n "$fonts_missing" ]; then
        say "ATENCAO: fontes embutidas faltando no pacote:$fonts_missing"
        say "Sem elas os icones podem virar caixinha; ver assets/fonts/README.md."
    else
        say "Fontes embutidas presentes (Lexend, JetBrainsMono Nerd, Material Symbols)."
    fi
}

if [ "$UNINSTALL" = 1 ]; then
    if [ ! -d "$DEST" ]; then
        say "Nada instalado em $DEST"
        exit 0
    fi
    backup=""
    if [ -f "$DEST/.sirius-install-backup" ]; then
        backup=$(cat "$DEST/.sirius-install-backup")
    fi
    aside="$DEST.sirius-uninstalled-$(stamp)"
    say "Movendo instalacao atual para $aside"
    run mv "$DEST" "$aside"
    if [ -n "$backup" ] && [ -d "$backup" ]; then
        say "Restaurando backup anterior: $backup -> $DEST"
        run mv "$backup" "$DEST"
    else
        say "Sem backup anterior para restaurar."
    fi
    say "Desinstalado. Remova a linha de autostart do Hyprland se voce a adicionou."
    say "Residuo que fica de proposito (apague a mao se quiser):"
    say "  $aside (a instalacao movida, com seu settings.json)"
    say "  $HOME/.cache/sirius-shell $HOME/.cache/wal"
    say "  $HOME/.local/state/sirius-shell $HOME/.local/share/sirius-shell"
    exit 0
fi

say "Origem:  $SRC"
say "Destino: $DEST"
check_deps

backup=""
if [ -d "$DEST" ]; then
    backup="$DEST.sirius-backup-$(stamp)"
    say "Instalacao existente sera guardada em $backup"
    run cp -a "$DEST" "$backup"
fi

# settings.json de quem ja usa nunca e apagado nem sobrescrito.
saved_settings=""
if [ -f "$DEST/config/settings.json" ]; then
    saved_settings=$(mktemp)
    if [ "$DRY" = 1 ]; then
        say "[dry-run] preservar $DEST/config/settings.json"
        rm -f "$saved_settings"; saved_settings=""
    else
        cp -a "$DEST/config/settings.json" "$saved_settings"
    fi
fi

run mkdir -p "$DEST"
# O pacote do convidado nunca leva backup de agente, cache, segredo
# nem o settings de outra pessoa.
if [ "$DRY" = 1 ]; then
    say "[dry-run] copiar $SRC -> $DEST (sem *.bak*, __pycache__, .git, settings.json, .env, *.key)"
else
    (cd "$SRC" && tar \
        --exclude='./.git' \
        --exclude='*.bak*' \
        --exclude='__pycache__' \
        --exclude='*.pyc' \
        --exclude='./config/settings.json' \
        --exclude='./.env' \
        --exclude='*.key' \
        -cf - .) | (cd "$DEST" && tar -xf -)
fi

if [ -n "$saved_settings" ]; then
    mkdir -p "$DEST/config"
    cp -a "$saved_settings" "$DEST/config/settings.json"
    rm -f "$saved_settings"
    say "settings.json existente preservado."
fi

if [ "$DRY" = 0 ] && [ -n "$backup" ]; then
    printf '%s\n' "$backup" > "$DEST/.sirius-install-backup"
fi

if [ "$DRY" = 1 ]; then
    say "[dry-run] nada foi instalado."
else
    say "Instalado. Confira com: python3 \"$DEST/scripts/doctor.py\""
    say "Suba com: qs -n -c sirius-shell"
fi
