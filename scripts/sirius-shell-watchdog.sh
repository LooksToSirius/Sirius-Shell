#!/bin/sh
# Sirius Shell watchdog: descobre a assinatura do Hyprland (sem ela o
# Quickshell nao enxerga workspaces/janelas) e mantem a shell viva.
export LANG=C.UTF-8
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
if [ -z "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
    for d in "$XDG_RUNTIME_DIR"/hypr/*/; do
        [ -d "$d" ] && HYPRLAND_INSTANCE_SIGNATURE=$(basename "$d")
    done
    export HYPRLAND_INSTANCE_SIGNATURE
fi
[ -z "$WAYLAND_DISPLAY" ] && export WAYLAND_DISPLAY=wayland-1
fails=0
while [ "$fails" -lt 5 ]; do
    start=$(date +%s)
    qs -n -c sirius-shell >>/tmp/sirius-shell.log 2>&1
    ran=$(( $(date +%s) - start ))
    [ "$ran" -gt 60 ] && fails=0 || fails=$((fails + 1))
    sleep 2
done
