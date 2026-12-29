#!/bin/bash
# Limpeza segura dos *.bak* acumulados na arvore da Sirius.
# Padrao e so listar (dry-run). Com --apply, MOVE os arquivos para
# uma pasta fora da arvore, com manifesto; nunca apaga de vez.
# Uso: scripts/clean-baks.sh [--apply] [diretorio-da-shell]
set -eu

APPLY=0
ROOT=""
for arg in "$@"; do
    case "$arg" in
        --apply) APPLY=1 ;;
        *) ROOT=$arg ;;
    esac
done
ROOT=${ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
TRASH="$HOME/.local/state/sirius-shell/baks-removidos-$(date +%Y%m%d-%H%M%S)"

count=$(find "$ROOT" -name '*.bak*' -type f | wc -l)
echo "$count arquivo(s) *.bak* em $ROOT"
if [ "$count" -eq 0 ]; then
    exit 0
fi
find "$ROOT" -name '*.bak*' -type f | sort | head -20
[ "$count" -le 20 ] || echo "... e mais $((count - 20))"

if [ "$APPLY" = 0 ]; then
    echo "Dry-run: nada movido. Rode com --apply para mover para $TRASH"
    exit 0
fi

mkdir -p "$TRASH"
find "$ROOT" -name '*.bak*' -type f -print0 |
while IFS= read -r -d '' file; do
    rel=${file#"$ROOT"/}
    mkdir -p "$TRASH/$(dirname -- "$rel")"
    mv "$file" "$TRASH/$rel"
    printf '%s\n' "$rel" >> "$TRASH/manifesto.txt"
done
echo "Movidos para $TRASH (manifesto em $TRASH/manifesto.txt)."
echo "Confira a shell funcionando antes de apagar essa pasta."
