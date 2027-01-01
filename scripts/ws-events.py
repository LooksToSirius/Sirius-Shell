#!/usr/bin/env python3
"""Workspaces em tempo real: escuta o socket2 do Hyprland e emite
uma linha JSON {active, occupied} a cada mudanca. Sem polling de
estado; heartbeat de 5s so pra barra saber que o processo vive.

Com --windows (intellihide da barra ligado, opt-in), emite tambem
{windows, activeWs}: geometria das janelas mapeadas por monitor,
pra barra saber se alguma janela invade a faixa dela. Desligado,
nenhuma consulta extra acontece: custo zero no padrao.

Auto-recuperacao: se o socket some/fecha (Hyprland reiniciou,
assinatura trocou, shell subiu sem HYPRLAND_INSTANCE_SIGNATURE),
redescobre a instancia viva via hypr.find_signature e reconecta,
sem sair. Antes: sem socket2 na subida o processo retornava e a
barra dependia do restart dela; com assinatura velha, morria.
"""
import json, os, select, socket, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hypr

EVENTS = ("workspace>>", "focusedmon>>", "openwindow>>", "closewindow>>",
          "movewindow>>", "createworkspace>>", "destroyworkspace>>",
          "urgent>>")
# Eventos que mudam geometria/foco e importam pro intellihide.
WINDOW_EVENTS = EVENTS + ("activewindow>>", "fullscreen>>",
                          "changefloatingmode>>", "monitoradded>>",
                          "monitorremoved>>")
HEARTBEAT_S = 5
WANT_WINDOWS = "--windows" in sys.argv


def query(cmd):
    p = hypr.sock_path(".socket.sock")
    if not p:
        return None
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(2)
            s.connect(p)
            s.sendall(cmd.encode())
            data = b""
            while True:
                chunk = s.recv(65536)
                if not chunk:
                    break
                data += chunk
        return json.loads(data)
    except Exception:
        return None


def parse_windows(clients, monitors):
    """Geometria local ao monitor de cada janela mapeada e o
    workspace ativo de cada monitor. Puro, testavel sem Hyprland."""
    by_id = {}
    active_ws = {}
    for m in monitors or []:
        by_id[m.get("id")] = m
        ws = (m.get("activeWorkspace") or {}).get("id")
        if m.get("name") is not None and ws is not None:
            active_ws[m["name"]] = ws
    windows = []
    for c in clients or []:
        if not c.get("mapped", True) or c.get("hidden"):
            continue
        mon = by_id.get(c.get("monitor"))
        if mon is None:
            continue
        at = c.get("at") or [0, 0]
        size = c.get("size") or [0, 0]
        windows.append({
            "monitor": mon.get("name"),
            "workspace": (c.get("workspace") or {}).get("id"),
            "x": at[0] - mon.get("x", 0),
            "y": at[1] - mon.get("y", 0),
            "w": size[0], "h": size[1],
            "floating": bool(c.get("floating")),
            "fullscreen": bool(c.get("fullscreen")),
        })
    return windows, active_ws


_last = {"active": -1, "occupied": []}


def emit(refresh=True):
    # Heartbeat emite o estado em cache, sem consultar o
    # compositor: duas consultas com timeout de 2s cada podiam
    # atrasar o heartbeat alem do limite da barra (12s) e ela
    # religava o processo achando que tinha travado. No modo
    # --windows o heartbeat refresca so a geometria (resize com o
    # mouse nao emite evento confiavel); 1 consulta a cada 5s,
    # apenas com o intellihide ligado.
    if refresh:
        act = query("j/activeworkspace") or {}
        wss = query("j/workspaces") or []
        occ = [w["id"] for w in wss
               if w.get("id", 0) > 0 and w.get("windows", 0) > 0]
        _last["active"] = act.get("id", -1)
        _last["occupied"] = occ
    if WANT_WINDOWS and refresh is not False:
        windows, active_ws = parse_windows(
            query("j/clients"), query("j/monitors"))
        _last["windows"] = windows
        _last["activeWs"] = active_ws
    print(json.dumps(_last), flush=True)


def listen_once():
    """Uma sessao no socket2. Retorna quando a conexao cai."""
    p = hypr.sock_path(".socket2.sock")
    if not p:
        return False
    emit()
    events = WINDOW_EVENTS if WANT_WINDOWS else EVENTS
    with socket.socket(socket.AF_UNIX) as s:
        s.connect(p)
        buf = b""
        while True:
            ready, _, _ = select.select([s], [], [], HEARTBEAT_S)
            if not ready:
                # Sem --windows: heartbeat do cache. Com: refresca
                # a geometria, sem reemitir workspace do zero.
                emit(refresh=False if not WANT_WINDOWS else None)
                continue
            chunk = s.recv(4096)
            if not chunk:
                print("[sirius:ws-events] socket2 fechou, reconectando",
                      file=sys.stderr, flush=True)
                return True
            buf += chunk
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                if line.decode(errors="ignore").startswith(events):
                    emit()


def main():
    while True:
        try:
            listen_once()
        except Exception as exc:
            # Motivo no log antes de religar (auditoria P2): o
            # religamento silencioso escondia a causa.
            print(f"[sirius:ws-events] caiu: {exc!r}, reconectando",
                  file=sys.stderr, flush=True)
        time.sleep(1)  # redescobre assinatura e reconecta sozinho


if __name__ == "__main__":
    main()
