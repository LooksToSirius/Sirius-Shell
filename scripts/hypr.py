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
  hypr.py dispatch <expr>   hyprctl dispatch <expr>
"""
import os, subprocess, sys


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


def main(argv):
    if len(argv) >= 3 and argv[1] == "workspace":
        try:
            ws = int(argv[2])
        except ValueError:
            return 2
        result = dispatch(f"hl.dsp.focus({{ workspace = {ws} }})")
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
