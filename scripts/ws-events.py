#!/usr/bin/env python3
"""Workspaces em tempo real: escuta o socket2 do Hyprland e emite
uma linha JSON {active, occupied} a cada mudanca. Sem polling."""
import glob, json, os, socket, sys

def sock_path(name):
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    base = os.path.join(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"), "hypr")
    if sig:
        p = os.path.join(base, sig, name)
        if os.path.exists(p):
            return p
    hits = sorted(glob.glob(os.path.join(base, "*", name)))
    return hits[-1] if hits else None

def query(cmd):
    p = sock_path(".socket.sock")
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

def main():
    emit()
    p = sock_path(".socket2.sock")
    if not p:
        return
    events = ("workspace>>", "focusedmon>>", "openwindow>>", "closewindow>>",
              "movewindow>>", "createworkspace>>", "destroyworkspace>>",
              "urgent>>")
    with socket.socket(socket.AF_UNIX) as s:
        s.connect(p)
        buf = b""
        while True:
            chunk = s.recv(4096)
            if not chunk:
                break
            buf += chunk
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                if line.decode(errors="ignore").startswith(events):
                    emit()

if __name__ == "__main__":
    main()
