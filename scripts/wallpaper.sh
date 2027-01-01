#!/usr/bin/env bash
# Uso: wallpaper.sh <imagem> [scheme] [mode]
# Troca o fundo na hora e gera a paleta (matugen) com cache:
# voltar pra um wallpaper ja usado nao paga os ~0,5s do matugen
# de novo. Quem sincroniza terminal/navegador/Spotify/borda e a
# shell ao ver a paleta nova (scripts/theme-sync.py, um processo
# so); aqui nao roda mais spicetify/pywalfox em sequencia, que
# atrasava a troca e ainda duplicava o pywalfox da shell.
set -euo pipefail
IMG="${1:?imagem}"; SCHEME="${2:-scheme-tonal-spot}"; MODE="${3:-dark}"
STATE="$HOME/.local/state/sirius-shell"; mkdir -p "$STATE"
CFG="$HOME/.config/quickshell/sirius-shell/theme/matugen.toml"
MATUGEN="$(command -v matugen || echo "$HOME/.local/bin/matugen")"
# Fundo primeiro: o crossfade comeca ja, a paleta chega depois.
printf '%s' "$IMG" > "$STATE/current-wallpaper"
CACHE_DIR="$HOME/.cache/sirius-shell/matugen"; mkdir -p "$CACHE_DIR"
KEY="$(stat -c '%n|%s|%Y' "$IMG" 2>/dev/null || printf '%s' "$IMG")"
KEY="$(printf '%s|%s|%s' "$KEY" "$SCHEME" "$MODE" | sha256sum | cut -d' ' -f1)"
CACHED="$CACHE_DIR/$KEY.json"
if [ -f "$CACHED" ]; then
    cp "$CACHED" "$STATE/colors.json.tmp"
    mv "$STATE/colors.json.tmp" "$STATE/colors.json"
else
    "$MATUGEN" image "$IMG" --type "$SCHEME" --mode "$MODE" --config "$CFG" --prefer saturation --quiet
    cp "$STATE/colors.json" "$CACHED" 2>/dev/null || true
fi
