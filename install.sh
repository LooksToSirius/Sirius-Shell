#!/bin/sh
# Sirius Shell installer.
# Idempotent and reversible: backs up whatever exists and preserves
# an existing settings.json. Optional tools that are missing are
# offered once, with consent: user-space ones (spicetify, pywalfox)
# install into your home with no password, system packages go
# through your package manager with the password typed by you in
# this terminal. Sirius never sees it. Existing installs and your
# own themes are never touched.
# Usage: ./install.sh [--dry-run] [--with-optional|--no-optional]
#        ./install.sh --uninstall [--dry-run]
set -eu

SRC=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
CONFIG_HOME=${XDG_CONFIG_HOME:-"$HOME/.config"}
DEST="$CONFIG_HOME/quickshell/sirius-shell"
DRY=0
UNINSTALL=0
OPTIONAL=ask
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY=1 ;;
        --uninstall) UNINSTALL=1 ;;
        --with-optional) OPTIONAL=yes ;;
        --no-optional) OPTIONAL=no ;;
        -h|--help)
            echo "Usage: $0 [--dry-run] [--with-optional|--no-optional]"
            echo "       $0 --uninstall [--dry-run]"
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
    PATH="$PATH:$HOME/.local/bin"
    missing=""
    for cmd in Hyprland qs matugen cava ffmpeg pw-record python3; do
        command -v "$cmd" >/dev/null 2>&1 || missing="$missing $cmd"
    done
    if [ -n "$missing" ]; then
        say "WARNING: required dependencies missing:$missing"
        say "Installation continues, but the shell may not start fully without them."
        say "See DEPENDENCIES.md for the install command for your distro."
    else
        say "Required dependencies present."
    fi
    optional=$(python3 "$SRC/scripts/optional-deps.py" plan 2>/dev/null || true)
    if [ -n "$optional" ]; then
        say "Optional tools missing (each feature degrades on its own):"
        say "$optional"
    fi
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

offer_optional() {
    deps_src=$DEST
    [ "$DRY" = 1 ] && deps_src=$SRC
    plan=$(python3 "$deps_src/scripts/optional-deps.py" plan 2>/dev/null || true)
    [ -n "$plan" ] || return 0
    sys_cmd=$(python3 "$deps_src/scripts/optional-deps.py" system-command 2>/dev/null || true)
    if [ "$DRY" = 1 ]; then
        say "[dry-run] would offer to install the optional tools above"
        say "[dry-run] user-space, no password: spicetify, pywalfox (if missing)"
        [ -z "$sys_cmd" ] || say "[dry-run] system packages, your password in this terminal: $sys_cmd"
        return 0
    fi
    consent=$OPTIONAL
    if [ "$consent" = ask ]; then
        if [ -t 0 ]; then
            printf 'Install the missing optional tools now? [y/N] '
            read -r answer || answer=""
            case "$answer" in y|Y|yes|YES|s|S|sim) consent=yes ;; *) consent=no ;; esac
        else
            consent=no
            say "Optional tools not installed (no terminal to ask)."
            say "Re-run with --with-optional to install them."
        fi
    fi
    [ "$consent" = yes ] || { say "Optional tools skipped; features degrade on their own."; return 0; }
    python3 "$DEST/scripts/optional-deps.py" install-user || true
    if [ -n "$sys_cmd" ]; then
        say "System packages (type your password here; Sirius never sees it):"
        say "  $sys_cmd"
        # Intentional word splitting: command built from fixed catalog.
        # shellcheck disable=SC2086
        $sys_cmd || say "Package install did not finish; optional features stay off."
    fi
}

offer_optional

if [ "$DRY" = 1 ]; then
    say "[dry-run] nothing was installed."
else
    say "Installed. Check with: python3 \"$DEST/scripts/doctor.py\""
    say "Start with: qs -n -c sirius-shell"
fi
