#!/bin/sh
# Sirius Shell watchdog: descobre a assinatura do Hyprland (sem ela o
# Quickshell nao enxerga workspaces/janelas e o hyprctl do clique de
# workspace morre em silencio) e mantem a shell viva.
# A assinatura e redescoberta a CADA subida, nao so na primeira:
# se o Hyprland reiniciar, a antiga aponta pra um socket morto.
# Mesmo sem isso, scripts/hypr.py descobre na hora do clique.
export LANG=C.UTF-8
# RAM em repouso: arenas de malloc limitadas e trim agressivo
# devolvem paginas das superficies descarregadas ao sistema
# em vez de segurar RSS alto depois de abrir configuracoes.
export MALLOC_ARENA_MAX=2
export MALLOC_TRIM_THRESHOLD_=65536
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
[ -z "$WAYLAND_DISPLAY" ] && export WAYLAND_DISPLAY=wayland-1
discover_signature() {
    # Instancia viva = .socket.sock mais recente em hypr/*/
    newest=""
    for sock in "$XDG_RUNTIME_DIR"/hypr/*/.socket.sock; do
        [ -S "$sock" ] || continue
        if [ -z "$newest" ] || [ "$sock" -nt "$newest" ]; then
            newest="$sock"
        fi
    done
    if [ -n "$newest" ]; then
        HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$newest")")
        export HYPRLAND_INSTANCE_SIGNATURE
    fi
}
# Guarda Qt/Quickshell: se o Qt do sistema mudou sem recompilar o
# Quickshell, o reload quebra. Detecta pelo aviso do proprio qs e
# notifica uma vez por par de versoes (nunca recompila sozinho:
# rebuild pede senha). Ver DEPENDENCIES.md.
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
qt_guard() {
    python3 "$SCRIPT_DIR/qt_guard.py" check --notify \
        >>/tmp/sirius-shell.log 2>&1 || true
}
fails=0
while [ "$fails" -lt 5 ]; do
    discover_signature
    # Guarda em segundo plano: notifica desencontro Qt sem segurar
    # a barra. Apos execucao longa, religa quase na hora; o backoff
    # de 2s so vale para falha rapida em sequencia.
    qt_guard &
    start=$(date +%s)
    qs -n -c sirius-shell >>/tmp/sirius-shell.log 2>&1
    ran=$(( $(date +%s) - start ))
    if [ "$ran" -gt 60 ]; then fails=0; sleep 0.2; else fails=$((fails + 1)); sleep 2; fi
done
# Desistiu: avisar em vez de sumir em silencio (auditoria P2).
echo "[sirius:watchdog] shell falhou 5 vezes seguidas, watchdog parando. Log: /tmp/sirius-shell.log" >>/tmp/sirius-shell.log
command -v notify-send >/dev/null 2>&1 && notify-send -u critical \
    "Sirius Shell stopped" \
    "The shell crashed 5 times in a row and the watchdog gave up. See /tmp/sirius-shell.log" || true
