#!/usr/bin/env python3
# Sirius Shell - atalhos globais.
# Le Config.keybinds de settings.json, detecta conflito com os binds
# atuais do Hyprland (keybinds.lua no diretorio do Hyprland) e gera
# sirius-keybinds.lua ao lado dele com os combos livres. Instalacao
# nova sem diretorio/keybinds.lua: apply cria os dois (status diz o
# que foi criado e se o hyprland.lua le o keybinds.lua).
# Combo em conflito NAO e aplicado por padrao. Se o Rafael confirmar
# "Substituir" (settings.json: keybindOverrides), o arquivo gerenciado
# desativa a bind antiga com hl.unbind + marcador -- sirius-substituido
# ANTES de registrar a da Sirius. keybinds.lua nunca e tocado: a antiga
# continua la e "Restaurar antiga" remove o unbind, ela volta no reload.
# Backup com timestamp em ~/rice-backup/sirius-keybinds-20261229/.
import json, os, re, shutil, subprocess, sys, time

HOME = os.path.expanduser("~")
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config/settings.json")

def _config_dir(env, dotfiles_rel, xdg_rel):
    """Diretorio de config sem caminho fixo da maquina do autor:
    env explicita > ~/.dotfiles/<rel> se existir > XDG_CONFIG_HOME."""
    if os.environ.get(env):
        return os.path.expanduser(os.environ[env])
    dot = os.path.join(HOME, ".dotfiles", dotfiles_rel)
    if os.path.isdir(dot):
        return dot
    xdg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    return os.path.join(xdg, xdg_rel)
HYPR_DIR = _config_dir("SIRIUS_HYPR_DIR", "hypr", "hypr")
KEYBINDS = os.path.join(HYPR_DIR, "keybinds.lua")
MANAGED = os.path.join(HYPR_DIR, "sirius-keybinds.lua")
BACKUP = os.path.join(HOME, "rice-backup/sirius-keybinds-20261229")

ACTIONS = [
    ("launcher", "Launcher", "SUPER+SPACE"),
    ("overview", "Overview", "SUPER+TAB"),
    ("panel", "Menu central", "SUPER+SHIFT+SPACE"),
    ("notifications", "Notificações", "SUPER+SHIFT+N"),
    ("settings", "Configurações", "SUPER+SHIFT+X"),
    ("binds", "Painel de atalhos", "SUPER+H"),
    ("lock", "Bloquear (Sirius)", "SUPER+L"),
    ("caffeine", "Cafeína", "SUPER+SHIFT+C"),
    ("dock", "Mostrar/ocultar dock", "SUPER+SHIFT+D"),
    ("analyzer", "Mostrar/ocultar analisador", "SUPER+SHIFT+A"),
    ("tasks", "Gerenciador de tarefas", "CTRL+SHIFT+ESCAPE"),
    ("captureFull", "Captura: tela cheia", "PRINT"),
    ("captureRegion", "Captura: região", "SUPER+CTRL+P"),
    ("captureWindow", "Captura: janela ativa", "SUPER+SHIFT+PRINT"),
    ("captureAnnotate", "Captura: anotar (satty)", "SUPER+SHIFT+P"),
    ("captureRecord", "Gravação de tela", "SUPER+SHIFT+R"),
    ("wallpaper", "Seletor de wallpaper", "SUPER+W"),
    ("player", "Sirius Player", "SUPER+SHIFT+M"),
    ("clipboard", "Clipboard", "SUPER+SHIFT+V"),
    ("playPause", "Tocar/pausar", "XF86AUDIOPLAY"),
    ("nextTrack", "Próxima faixa", "XF86AUDIONEXT"),
    ("prevTrack", "Faixa anterior", "XF86AUDIOPREV"),
]
MODS = ["SUPER", "CTRL", "ALT", "SHIFT"]
ALIASES = {
    "CONTROL": "CTRL", "META": "SUPER", "WIN": "SUPER", "WINDOWS": "SUPER",
    "ESC": "ESCAPE", "RETURN": "RETURN", "ENTER": "RETURN",
    "PRTSCR": "PRINT", "PRINTSCREEN": "PRINT", "SPACEBAR": "SPACE",
}

def normalize(combo):
    if not combo:
        return ""
    parts = [p.strip().upper() for p in str(combo).replace("-", "+").split("+") if p.strip()]
    parts = [ALIASES.get(p, p) for p in parts]
    if not parts:
        return ""
    key = parts[-1]
    mods = [m for m in MODS if m in parts[:-1]]
    # modificadores desconhecidos entram antes da tecla, sem duplicar
    extra = [p for p in parts[:-1] if p not in MODS]
    return "+".join(mods + extra + [key])

def cfg():
    try:
        with open(SETTINGS) as f:
            return json.load(f)
    except Exception:
        return {}

def shell_binds():
    stored = cfg().get("keybinds") or {}
    out = []
    for action_id, title, default in ACTIONS:
        combo = normalize(stored.get(action_id, default))
        out.append({"id": action_id, "title": title, "combo": combo,
                    "default": default})
    return out

def clean_action(snippet, variables):
    m = re.search(r'exec_cmd\(\s*"([^"]*)"', snippet)
    if m:
        return m.group(1)
    m = re.search(r'exec_cmd\(\s*([A-Za-z_][\w]*)', snippet)
    if m and m.group(1) in variables:
        return variables[m.group(1)]
    m = re.search(r'exec_cmd\(\s*os\.getenv\("HOME"\)\s*\.\.\s*"([^"]*)"', snippet)
    if m:
        return "~" + m.group(1)
    m = re.search(r'hl\.dsp\.([a-z_.]+)\(([^)]*)\)', snippet)
    if m:
        arg = re.sub(r'\s+', ' ', m.group(2)).strip()
        return m.group(1) + (" " + arg if arg else "")
    return "ação do Hyprland"

def hypr_binds():
    try:
        with open(KEYBINDS) as f:
            text = f.read()
    except Exception:
        return []
    # comentarios fora: um bind comentado nao pode virar conflito
    text = "\n".join(l for l in text.splitlines()
                     if not l.lstrip().startswith("--"))
    variables = dict(re.findall(r'local\s+([A-Za-z_]\w*)\s*=\s*"([^"]*)"', text))
    main_mod = variables.get("mainMod", "SUPER").upper()
    binds, seen = [], set()
    # loops de workspace: mainMod .. " + " .. i / " + SHIFT + " .. i
    for m in re.finditer(r'hl\.bind\(\s*mainMod\s*\.\.\s*"([^"]*)"\s*\.\.\s*i\s*,\s*(hl\.dsp\.[^\n]*)', text):
        for i in range(1, 10):
            combo = normalize(main_mod + m.group(1) + str(i))
            if combo not in seen:
                seen.add(combo)
                binds.append({"combo": combo,
                              "action": clean_action(m.group(2), variables).replace("workspace = i", "workspace = " + str(i)),
                              "source": "keybinds.lua"})
    pattern = re.compile(
        r'hl\.bind\(\s*(?:(mainMod)\s*\.\.\s*)?"([^"]*)"\s*,\s*(.{0,420}?)(?=hl\.bind\(|\nfor\s|\Z)',
        re.S)
    for m in pattern.finditer(text):
        raw = (main_mod if m.group(1) else "") + m.group(2)
        combo = normalize(raw)
        if not combo or combo in seen:
            continue
        seen.add(combo)
        binds.append({"combo": combo,
                      "action": clean_action(m.group(3), variables),
                      "source": "keybinds.lua"})
    binds.sort(key=lambda b: b["combo"])
    return binds

def overrides():
    o = cfg().get("keybindOverrides") or {}
    return o if isinstance(o, dict) else {}

def status():
    hypr = hypr_binds()
    hypr_map = {b["combo"]: b for b in hypr}
    shell = shell_binds()
    ov = overrides()
    counts = {}
    for b in shell:
        if b["combo"]:
            counts[b["combo"]] = counts.get(b["combo"], 0) + 1
    for b in shell:
        conflict = ""
        conflict_action = ""
        overridden = False
        replaced = ""
        if b["combo"] and counts.get(b["combo"], 0) > 1:
            conflict = "duplicado na Sirius"
        elif b["combo"] in hypr_map:
            old = hypr_map[b["combo"]]["action"]
            entry = ov.get(b["id"]) or {}
            if normalize(entry.get("combo", "")) == b["combo"]:
                overridden = True
                replaced = entry.get("old") or old
            else:
                conflict = "já usado no Hyprland: " + old
                conflict_action = old
        b["conflict"] = conflict
        b["conflictAction"] = conflict_action
        b["overridden"] = overridden
        b["replacedAction"] = replaced
        b["applied"] = bool(b["combo"] and not conflict)
    disabled = {b["combo"] for b in shell if b["overridden"]}
    for h in hypr:
        h["disabled"] = h["combo"] in disabled
    # Estado honesto da instalacao: numa maquina nova o diretorio e
    # o keybinds.lua podem nem existir (apply cria), e o arquivo so
    # vale se o hyprland.lua fizer require("keybinds") -- sem isso
    # os atalhos gerados nao sao lidos, e a UI nao pode fingir que sim.
    return {"shell": shell, "hypr": hypr,
            "hyprDir": HYPR_DIR,
            "keybindsFile": KEYBINDS,
            "keybindsExists": os.path.exists(KEYBINDS),
            "managedFile": MANAGED,
            "managedExists": os.path.exists(MANAGED),
            "keybindsRequired": keybinds_required()}

def keybinds_required():
    """True/False se da pra saber, None se nao ha hyprland.lua."""
    try:
        with open(os.path.join(HYPR_DIR, "hyprland.lua")) as f:
            text = f.read()
    except Exception:
        return None
    return bool(re.search(r'require\s*\(?\s*["\']keybinds["\']', text))

def run_hypr(*args):
    env = dict(os.environ)
    env.setdefault("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    env.setdefault("WAYLAND_DISPLAY", "wayland-1")
    hypr = os.path.join(env["XDG_RUNTIME_DIR"], "hypr")
    if os.path.isdir(hypr) and os.listdir(hypr):
        env.setdefault("HYPRLAND_INSTANCE_SIGNATURE", sorted(os.listdir(hypr))[0])
    return subprocess.run(args, capture_output=True, text=True, env=env, timeout=20)

def apply():
    st = status()
    created = []
    try:
        # Instalacao nova: ~/.config/hypr/ (ou o dir configurado)
        # pode nao existir; sem criar, open(MANAGED, "w") quebrava
        # com FileNotFoundError e nenhum atalho era aplicado.
        if not os.path.isdir(HYPR_DIR):
            created.append(HYPR_DIR)
        os.makedirs(HYPR_DIR, exist_ok=True)
        os.makedirs(BACKUP, exist_ok=True)
    except OSError as e:
        print(json.dumps({"error": "não consegui criar %s: %s"
                          % (HYPR_DIR, e)}, ensure_ascii=False))
        return 1
    for path in (KEYBINDS, MANAGED):
        if os.path.exists(path):
            dst = os.path.join(BACKUP, os.path.basename(path))
            if not os.path.exists(dst):
                shutil.copy2(path, dst)
    # Backup com timestamp sempre que uma substituicao entra ou sai,
    # pra existir caminho de volta fora da UI tambem.
    managed_now = ""
    if os.path.exists(MANAGED):
        with open(MANAGED) as f:
            managed_now = f.read()
    if any(b["overridden"] for b in st["shell"]) or "sirius-substituido" in managed_now:
        stamp = time.strftime("%Y%m%d-%H%M%S")
        for path in (KEYBINDS, MANAGED):
            if os.path.exists(path):
                shutil.copy2(path, os.path.join(
                    BACKUP, os.path.basename(path) + ".bak-override-" + stamp))
    lines = ["-- Gerado pela Sirius Shell (Configuracoes > Atalhos). Nao editar a mao.",
             "-- Conflito sem substituicao confirmada NAO entra aqui.",
             "-- Substituicao: unbind desativa a antiga so neste arquivo",
             "-- (keybinds.lua intacto); restaurar remove o unbind."]
    for b in st["shell"]:
        if b["applied"]:
            keys = " + ".join(b["combo"].split("+"))
            if b["overridden"]:
                old = str(b["replacedAction"]).replace("\n", " ")
                lines.append('-- sirius-substituido: %s era "%s" em keybinds.lua'
                             ' (intacto); restaurar em Configuracoes > Atalhos'
                             % (b["combo"], old))
                lines.append('hl.unbind("%s")' % keys)
            lines.append('hl.bind("%s", hl.dsp.global("sirius:%s"), { description = "Sirius: %s" })'
                         % (keys, b["id"], b["title"]))
        elif b["combo"]:
            lines.append('-- conflito, nao aplicado: %s -> sirius:%s (%s)'
                         % (b["combo"], b["id"], b["conflict"]))
    try:
        if not os.path.exists(MANAGED):
            created.append(MANAGED)
        with open(MANAGED, "w") as f:
            f.write("\n".join(lines) + "\n")
        if not os.path.exists(KEYBINDS):
            # Sem keybinds.lua (instalacao nova) o open(...).read()
            # abaixo quebrava. Cria um minimo, so com o require do
            # arquivo gerenciado; binds do usuario entram aqui.
            created.append(KEYBINDS)
            with open(KEYBINDS, "w") as f:
                f.write("-- Atalhos do Hyprland. Criado pela Sirius Shell\n"
                        "-- (nao existia); os seus binds entram neste arquivo.\n")
        with open(KEYBINDS) as f:
            text = f.read()
        if "sirius-keybinds" not in text:
            with open(KEYBINDS, "a") as f:
                f.write('\n-- Sirius Shell: atalhos globais (gerado, reversivel)\nrequire("sirius-keybinds")\n')
    except OSError as e:
        print(json.dumps({"error": "não consegui gravar os atalhos em %s: %s"
                          % (HYPR_DIR, e), "created": created},
                         ensure_ascii=False))
        return 1
    st["created"] = created
    st["keybindsExists"] = os.path.exists(KEYBINDS)
    st["managedExists"] = os.path.exists(MANAGED)
    st["keybindsRequired"] = keybinds_required()
    try:
        out = run_hypr("hyprctl", "reload")
        errors = run_hypr("hyprctl", "configerrors").stdout.strip()
        st["reload"] = (out.stdout or out.stderr).strip()
        st["configErrors"] = errors
    except (OSError, subprocess.TimeoutExpired) as e:
        # Arquivos gravados, mas sem hyprctl/Hyprland rodando nao
        # houve reload: dizer isso, nao fingir que aplicou ao vivo.
        st["reload"] = "não recarregado (hyprctl indisponível: %s); " \
            "os atalhos valem na próxima sessão do Hyprland" % e
        st["configErrors"] = ""
    print(json.dumps(st, ensure_ascii=False))
    return 0

def set_override(action_id, on):
    """Substituir/restaurar pela CLI (a UI faz via Config + apply)."""
    st = status()
    target = next((b for b in st["shell"] if b["id"] == action_id), None)
    if target is None:
        print(json.dumps({"error": "ação desconhecida: " + action_id},
                         ensure_ascii=False))
        return 1
    data = cfg()
    ov = dict(overrides())
    if on:
        if target["overridden"]:
            pass
        elif not target["conflictAction"]:
            print(json.dumps({"error": "sem conflito pra substituir: "
                              + action_id}, ensure_ascii=False))
            return 1
        else:
            ov[action_id] = {"combo": target["combo"],
                             "old": target["conflictAction"]}
    else:
        ov.pop(action_id, None)
    data["keybindOverrides"] = ov
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    tmp = SETTINGS + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(tmp, SETTINGS)
    return apply()

if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "apply":
        sys.exit(apply())
    elif cmd in ("override", "restore") and len(sys.argv) > 2:
        sys.exit(set_override(sys.argv[2], cmd == "override"))
    else:
        print(json.dumps(status(), ensure_ascii=False))
