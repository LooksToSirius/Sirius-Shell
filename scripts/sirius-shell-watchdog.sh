#!/bin/sh
# Sirius Shell watchdog: descobre a assinatura do Hyprland (sem ela o
# Quickshell nao enxerga workspaces/janelas e o hyprctl do clique de
# workspace morre em silencio) e mantem a shell viva.
# A assinatura e redescoberta a CADA subida, nao so na primeira:
# se o Hyprland reiniciar, a antiga aponta pra um socket morto.
# Mesmo sem isso, scripts/hypr.py descobre na hora do clique.
export LANG=C.UTF-8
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
fails=0
while [ "$fails" -lt 5 ]; do
    discover_signature
    start=$(date +%s)
    qs -n -c sirius-shell >>/tmp/sirius-shell.log 2>&1
    ran=$(( $(date +%s) - start ))
    [ "$ran" -gt 60 ] && fails=0 || fails=$((fails + 1))
    sleep 2
done
