#!/usr/bin/env bash
# Uso: wallpaper.sh <imagem> [scheme] [mode]
set -euo pipefail
IMG="${1:?imagem}"; SCHEME="${2:-scheme-tonal-spot}"; MODE="${3:-dark}"
STATE="$HOME/.local/state/sirius-shell"; mkdir -p "$STATE"
CFG="$HOME/.config/quickshell/sirius-shell/theme/matugen.toml"
MATUGEN="$(command -v matugen || echo "$HOME/.local/bin/matugen")"
"$MATUGEN" image "$IMG" --type "$SCHEME" --mode "$MODE" --config "$CFG" --prefer saturation --quiet
printf '%s' "$IMG" > "$STATE/current-wallpaper"
# Sirius Editorial no Spicetify segue a paleta (sem reiniciar o Spotify)
python3 "$HOME/.config/quickshell/sirius-shell/scripts/spicetify.py" sync >/dev/null 2>&1 || true
# Firefox dinâmico (pywalfox) segue o tema da shell
python3 "$HOME/.config/quickshell/sirius-shell/scripts/pywalfox.py" sync >/dev/null 2>&1 || true
