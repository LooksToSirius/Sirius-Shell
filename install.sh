#!/bin/sh
# Sirius Shell closed beta installer.
# Idempotent and reversible: backs up whatever exists, preserves
# an existing settings.json, installs no system packages and asks
# for no password. It only checks dependencies and lists missing ones.
# Usage: ./install.sh [--dry-run] | ./install.sh --uninstall [--dry-run]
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
            echo "Usage: $0 [--dry-run] | $0 --uninstall [--dry-run]"
            exit 0 ;;
        *) echo "unknown argument: $arg" >&2; exit 2 ;;
    esac
done

say() { printf '%s\n' "$*"; }
run() {
    if [ "$DRY" = 1 ]; then say "[dry-run] $*"; else "$@"; fi
}
stamp() { date +%Y%m%d-%H%M%S; }

check_deps() {
    PATH="/usr/local/sbin:/usr/local/bin:/usr/bin:/home/arch/.local/bin"
    missing=""
    for cmd in Hyprland qs matugen cava ffmpeg pw-record python3; do
        command -v "$cmd" >/dev/null 2>&1 || missing="$missing $cmd"
    done
    if [ -n "$missing" ]; then
        say "WARNING: required dependencies missing:$missing"
        say "Installation continues, but the shell may not start fully without them."
        say "See DEPENDENCIES.md; this installer does not install system packages."
    else
        say "Required dependencies present."
    fi
    optional=""
    for cmd in nmcli brightnessctl hyprsunset zenity curl pywalfox spicetify; do
        command -v "$cmd" >/dev/null 2>&1 || optional="$optional $cmd"
    done
    [ -z "$optional" ] || say "Optional tools missing (features degrade on their own):$optional"
    # Interface and icon fonts ship embedded (assets/fonts);
    # without them icons turn into boxes on distros lacking the packages.
    fonts_missing=""
    for f in Lexend.ttf JetBrainsMonoNerdFont-Regular.ttf \
             JetBrainsMonoNerdFont-Bold.ttf \
             MaterialSymbolsOutlined-Regular.ttf; do
        [ -f "$SRC/assets/fonts/$f" ] || fonts_missing="$fonts_missing $f"
    done
    if [ -n "$fonts_missing" ]; then
        say "WARNING: embedded fonts missing from the package:$fonts_missing"
        say "Without them icons may turn into boxes; see assets/fonts/README.md."
    else
        say "Embedded fonts present (Lexend, JetBrainsMono Nerd, Material Symbols)."
    fi
}

if [ "$UNINSTALL" = 1 ]; then
    if [ ! -d "$DEST" ]; then
        say "Nothing installed at $DEST"
        exit 0
    fi
    backup=""
    if [ -f "$DEST/.sirius-install-backup" ]; then
        backup=$(cat "$DEST/.sirius-install-backup")
    fi
    aside="$DEST.sirius-uninstalled-$(stamp)"
    say "Moving current install to $aside"
    run mv "$DEST" "$aside"
    if [ -n "$backup" ] && [ -d "$backup" ]; then
        say "Restoring previous backup: $backup -> $DEST"
        run mv "$backup" "$DEST"
    else
        say "No previous backup to restore."
    fi
    say "Uninstalled. Remove the Hyprland autostart line if you added one."
    say "Left behind on purpose (delete by hand if you want):"
    say "  $aside (the moved install, with your settings.json)"
    say "  $HOME/.cache/sirius-shell $HOME/.cache/wal"
    say "  $HOME/.local/state/sirius-shell $HOME/.local/share/sirius-shell"
    exit 0
fi

say "Source:  $SRC"
say "Target:  $DEST"
check_deps

backup=""
if [ -d "$DEST" ]; then
    backup="$DEST.sirius-backup-$(stamp)"
    say "Existing install will be kept at $backup"
    run cp -a "$DEST" "$backup"
fi

# An existing settings.json is never deleted or overwritten.
saved_settings=""
if [ -f "$DEST/config/settings.json" ]; then
    saved_settings=$(mktemp)
    if [ "$DRY" = 1 ]; then
        say "[dry-run] preserve $DEST/config/settings.json"
        rm -f "$saved_settings"; saved_settings=""
    else
        cp -a "$DEST/config/settings.json" "$saved_settings"
    fi
fi

run mkdir -p "$DEST"
# The guest package never carries agent backups, caches, secrets
# or someone else settings.
if [ "$DRY" = 1 ]; then
    say "[dry-run] copy $SRC -> $DEST (without *.bak*, __pycache__, .git, settings.json, .env, *.key)"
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
    say "Existing settings.json preserved."
fi

if [ "$DRY" = 0 ] && [ -n "$backup" ]; then
    printf '%s\n' "$backup" > "$DEST/.sirius-install-backup"
fi

if [ "$DRY" = 1 ]; then
    say "[dry-run] nothing was installed."
else
    say "Installed. Check with: python3 \"$DEST/scripts/doctor.py\""
    say "Start with: qs -n -c sirius-shell"
fi
