#!/usr/bin/env python3
"""Workspaces em tempo real: escuta o socket2 do Hyprland e emite
uma linha JSON {active, occupied} a cada mudanca. Sem polling de
estado; heartbeat de 5s so pra barra saber que o processo vive.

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
HEARTBEAT_S = 5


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


_last = {"active": -1, "occupied": []}


def emit(refresh=True):
    # Heartbeat emite o estado em cache, sem consultar o
    # compositor: duas consultas com timeout de 2s cada podiam
    # atrasar o heartbeat alem do limite da barra (12s) e ela
    # religava o processo achando que tinha travado.
    if refresh:
        act = query("j/activeworkspace") or {}
        wss = query("j/workspaces") or []
        occ = [w["id"] for w in wss
               if w.get("id", 0) > 0 and w.get("windows", 0) > 0]
        _last["active"] = act.get("id", -1)
        _last["occupied"] = occ
    print(json.dumps(_last), flush=True)


def listen_once():
    """Uma sessao no socket2. Retorna quando a conexao cai."""
    p = hypr.sock_path(".socket2.sock")
    if not p:
        return False
    emit()
    with socket.socket(socket.AF_UNIX) as s:
        s.connect(p)
        buf = b""
        while True:
            ready, _, _ = select.select([s], [], [], HEARTBEAT_S)
            if not ready:
                emit(refresh=False)  # heartbeat do cache
                continue
            chunk = s.recv(4096)
            if not chunk:
                print("[sirius:ws-events] socket2 fechou, reconectando",
                      file=sys.stderr, flush=True)
                return True
            buf += chunk
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                if line.decode(errors="ignore").startswith(EVENTS):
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
