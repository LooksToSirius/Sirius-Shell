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


def emit():
    act = query("j/activeworkspace") or {}
    wss = query("j/workspaces") or []
    occ = [w["id"] for w in wss if w.get("id", 0) > 0 and w.get("windows", 0) > 0]
    print(json.dumps({"active": act.get("id", -1), "occupied": occ}), flush=True)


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
                emit()  # heartbeat: barra detecta processo morto
                continue
            chunk = s.recv(4096)
            if not chunk:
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
        except Exception:
            pass
        time.sleep(1)  # redescobre assinatura e reconecta sozinho


if __name__ == "__main__":
    main()
