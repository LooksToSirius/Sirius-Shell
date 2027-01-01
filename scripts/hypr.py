#!/usr/bin/env python3
"""Ponte com o Hyprland que nao depende do ambiente de quem lancou
a shell.

Bug recorrente: clicar num workspace nao mudava de desktop. Causa:
a shell subia sem HYPRLAND_INSTANCE_SIGNATURE (restart manual via
nohup, fora do watchdog), e o `hyprctl dispatch` do clique morria
em silencio ("HYPRLAND_INSTANCE_SIGNATURE not set"). O destaque da
barra continuava certo porque o ws-events descobre o socket sozinho,
mascarando a falha.

Aqui a assinatura e descoberta na hora, do socket vivo mais recente
em $XDG_RUNTIME_DIR/hypr/*/.socket.sock, e injetada no ambiente do
hyprctl. Vale pra clique de workspace (barra, dock, overview) e
pra qualquer dispatch (sair da sessao).

Uso:
  hypr.py workspace <n>     foca o workspace n
  hypr.py move-window <n> <address|titulo>
                            move a janela pro workspace n sem seguir
  hypr.py dispatch <expr>   hyprctl dispatch <expr>
"""
import json, os, re, subprocess, sys


def hypr_base(env=None):
    env = os.environ if env is None else env
    runtime = env.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    return os.path.join(runtime, "hypr")


def find_signature(env=None, base=None):
    """Assinatura da instancia viva: env se o socket dela existe,
    senao o diretorio com .socket.sock mais recente. None se nao
    houver Hyprland acessivel."""
    env = os.environ if env is None else env
    base = hypr_base(env) if base is None else base
    sig = env.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    if sig and os.path.exists(os.path.join(base, sig, ".socket.sock")):
        return sig
    try:
        names = os.listdir(base)
    except OSError:
        return None
    candidates = []
    for name in names:
        sock = os.path.join(base, name, ".socket.sock")
        try:
            candidates.append((os.path.getmtime(sock), name))
        except OSError:
            continue
    if not candidates:
        return None
    return max(candidates)[1]


def sock_path(name, env=None, base=None):
    sig = find_signature(env, base)
    if not sig:
        return None
    base = hypr_base(env) if base is None else base
    path = os.path.join(base, sig, name)
    return path if os.path.exists(path) else None


def hypr_env(env=None, base=None):
    """Ambiente com a assinatura descoberta injetada (copia)."""
    out = dict(os.environ if env is None else env)
    sig = find_signature(out, base)
    if sig:
        out["HYPRLAND_INSTANCE_SIGNATURE"] = sig
    out.setdefault("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    return out


def dispatch(expr, env=None, base=None, runner=None):
    runner = subprocess.run if runner is None else runner
    return runner(["hyprctl", "dispatch", expr],
                  env=hypr_env(env, base), capture_output=True, text=True)


ADDRESS_RE = re.compile(r"^0x[0-9a-fA-F]+$")


def move_expr(workspace, address):
    """Dispatch Lua (Hyprland 0.57+) pra mover sem seguir a janela."""
    return ('hl.dsp.window.move({ workspace = "%d", follow = false, '
            'window = "address:%s" })' % (workspace, address))


def resolve_address(clients, needle):
    """Endereco exato vence; senao titulo/classe unicos. Ambiguo ou
    ausente retorna None: mover a janela errada e pior que nao mover."""
    if ADDRESS_RE.match(needle or ""):
        return needle if any(c.get("address") == needle
                             for c in clients) else None
    hits = [c for c in clients
            if needle in (c.get("title") or "", c.get("class") or "")]
    return hits[0].get("address") if len(hits) == 1 else None


def clients(env=None, base=None, runner=None):
    runner = subprocess.run if runner is None else runner
    result = runner(["hyprctl", "clients", "-j"],
                    env=hypr_env(env, base),
                    capture_output=True, text=True)
    if result.returncode != 0:
        return []
    try:
        data = json.loads(result.stdout)
    except ValueError:
        return []
    return data if isinstance(data, list) else []


def move_window(workspace, needle, env=None, base=None, runner=None):
    """Move e VERIFICA em clients: dispatch Lua responde ok mesmo
    quando a janela nao existe, entao ok nao prova nada."""
    if not 1 <= workspace <= 10:
        return 2
    address = resolve_address(clients(env, base, runner), needle)
    if not address:
        return 3
    result = dispatch(move_expr(workspace, address),
                      env=env, base=base, runner=runner)
    if result.returncode != 0:
        return result.returncode
    for c in clients(env, base, runner):
        if c.get("address") == address:
            ws = (c.get("workspace") or {}).get("id")
            return 0 if ws == workspace else 4
    return 4


def main(argv):
    if len(argv) >= 3 and argv[1] == "workspace":
        try:
            ws = int(argv[2])
        except ValueError:
            return 2
        result = dispatch(f"hl.dsp.focus({{ workspace = {ws} }})")
    elif len(argv) >= 4 and argv[1] == "move-window":
        try:
            ws = int(argv[2])
        except ValueError:
            return 2
        return move_window(ws, " ".join(argv[3:]))
    elif len(argv) >= 3 and argv[1] == "dispatch":
        result = dispatch(" ".join(argv[2:]))
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    if result.returncode != 0:
        print((result.stderr or result.stdout or "").strip(), file=sys.stderr)
    return result.returncode


if __name__ == "__main__":
    sys.exit(main(sys.argv))
