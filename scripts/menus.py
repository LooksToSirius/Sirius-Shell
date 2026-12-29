#!/usr/bin/env python3
"""Funcoes reais dos menus da Sirius (painel central).

Cada subcomando emite UMA linha JSON. Nada inventado: campo que o
sistema nao expoe sai null/ausente e a UI diz "indisponivel".
Acoes destrutivas (esquecer rede/dispositivo) sao comandos
explicitos, chamados so depois de confirmacao na UI.
Senha nunca passa por aqui.
"""
import json
import os
import subprocess
import sys
import urllib.parse
import urllib.request
import uuid


def run(args, timeout=15):
    return subprocess.run(args, capture_output=True, text=True,
                          timeout=timeout)


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False), flush=True)


def state_dir():
    d = os.environ.get("SIRIUS_STATE_DIR") or os.path.join(
        os.path.expanduser("~"), ".local", "state", "sirius-shell")
    os.makedirs(d, exist_ok=True)
    return d


def load_json_file(name, default):
    try:
        with open(os.path.join(state_dir(), name), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save_json_file(name, data):
    path = os.path.join(state_dir(), name)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    os.replace(tmp, path)


# ---------- audio ----------
def parse_pactl_devices(sinks, sources, info):
    def conv(items, default):
        out = []
        for it in items or []:
            out.append({
                "name": it.get("name", ""),
                "description": it.get("description") or it.get("name", ""),
                "default": it.get("name") == default,
                "state": it.get("state", ""),
            })
        return out
    return {
        "sinks": conv(sinks, info.get("default_sink_name", "")),
        "sources": conv([s for s in (sources or [])
                         if not s.get("name", "").endswith(".monitor")],
                        info.get("default_source_name", "")),
    }


def audio_devices():
    try:
        sinks = json.loads(run(["pactl", "--format=json", "list",
                                "sinks"]).stdout or "[]")
        sources = json.loads(run(["pactl", "--format=json", "list",
                                  "sources"]).stdout or "[]")
        info = json.loads(run(["pactl", "--format=json",
                               "info"]).stdout or "{}")
    except (OSError, subprocess.TimeoutExpired, ValueError):
        return {"sinks": [], "sources": [], "error": "pactl"}
    return parse_pactl_devices(sinks, sources, info)


# ---------- rede ----------
def parse_nmcli_terse(text):
    out = {}
    for line in text.splitlines():
        if ":" not in line:
            continue
        k, v = line.split(":", 1)
        out[k.strip()] = v.strip()
    return out


def network_details():
    try:
        dev = run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION",
                   "device", "status"]).stdout
        iface = conn = ""
        for line in dev.splitlines():
            p = line.split(":")
            if len(p) >= 4 and p[2] == "connected" and p[1] != "loopback":
                iface, conn = p[0], ":".join(p[3:])
                break
        if not iface:
            return {"connected": False}
        show = parse_nmcli_terse(run(
            ["nmcli", "-t", "device", "show", iface]).stdout)
        dns = [show[k] for k in sorted(show)
               if k.startswith("IP4.DNS") and show[k]]
        return {
            "connected": True, "iface": iface, "connection": conn,
            "ip": show.get("IP4.ADDRESS[1]", "").split("/")[0] or None,
            "gateway": show.get("IP4.GATEWAY") or None,
            "dns": dns,
            "speed": show.get("GENERAL.SPEED") or None,
            "mac": show.get("GENERAL.HWADDR") or None,
        }
    except (OSError, subprocess.TimeoutExpired):
        return {"connected": False, "error": "nmcli"}


def network_saved():
    try:
        out = run(["nmcli", "-t", "-f", "NAME,TYPE", "connection",
                   "show"]).stdout
    except (OSError, subprocess.TimeoutExpired):
        return {"saved": [], "error": "nmcli"}
    saved = []
    for line in out.splitlines():
        if ":" not in line:
            continue
        name, typ = line.rsplit(":", 1)
        if "wireless" in typ:
            saved.append(name)
    return {"saved": sorted(saved)}


# ---------- bluetooth ----------
def parse_bt_info(text):
    info = {"connected": False, "paired": False, "trusted": False,
            "battery": None, "alias": ""}
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("Alias:"):
            info["alias"] = s.split(":", 1)[1].strip()
        elif s.startswith("Connected:"):
            info["connected"] = s.endswith("yes")
        elif s.startswith("Paired:"):
            info["paired"] = s.endswith("yes")
        elif s.startswith("Trusted:"):
            info["trusted"] = s.endswith("yes")
        elif s.startswith("Battery Percentage:"):
            # "Battery Percentage: 0x50 (80)"
            tail = s.rsplit("(", 1)[-1].rstrip(")")
            try:
                info["battery"] = int(tail)
            except ValueError:
                pass
    return info


def bluetooth_info(macs):
    out = {}
    for mac in macs:
        try:
            out[mac] = parse_bt_info(
                run(["bluetoothctl", "info", mac], timeout=8).stdout)
        except (OSError, subprocess.TimeoutExpired):
            out[mac] = parse_bt_info("")
    return {"devices": out}


# ---------- clima ----------
def parse_weather(data):
    cur = (data.get("current_condition") or [{}])[0]
    days = []
    for d in (data.get("weather") or [])[:3]:
        hours = []
        for h in d.get("hourly") or []:
            t = str(h.get("time", "0")).zfill(4)
            hours.append({
                "time": t[:2] + ":" + t[2:],
                "temp": h.get("tempC"),
                "rain": h.get("chanceofrain"),
                "desc": ((h.get("weatherDesc") or [{}])[0]
                         .get("value", "")),
            })
        days.append({
            "date": d.get("date", ""),
            "min": d.get("mintempC"), "max": d.get("maxtempC"),
            "hours": hours,
        })
    return {
        "temp": cur.get("temp_C"), "feels": cur.get("FeelsLikeC"),
        "humidity": cur.get("humidity"), "wind": cur.get("windspeedKmph"),
        "desc": ((cur.get("weatherDesc") or [{}])[0].get("value", "")),
        "days": days,
    }


def weather(city, lang):
    url = ("https://wttr.in/" + urllib.parse.quote(city)
           + "?format=j1&lang=" + urllib.parse.quote(lang))
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "curl"})
        with urllib.request.urlopen(req, timeout=8) as r:
            return parse_weather(json.loads(r.read().decode("utf-8")))
    except Exception:
        return {"error": "weather", "days": []}


# ---------- bateria ----------
def parse_upower(text):
    devs = []
    cur = None
    for line in text.splitlines():
        if line.startswith("Device:"):
            if cur:
                devs.append(cur)
            cur = {"device": line.split(":", 1)[1].strip()}
            continue
        if cur is None or ":" not in line:
            continue
        k, v = line.split(":", 1)
        cur[k.strip()] = v.strip()
    if cur:
        devs.append(cur)
    out = []
    for d in devs:
        if "percentage" not in d:
            continue
        out.append({
            "device": d["device"],
            "model": d.get("model", ""),
            "pct": d.get("percentage", ""),
            "state": d.get("state", ""),
            "time_to_empty": d.get("time to empty") or None,
            "time_to_full": d.get("time to full") or None,
            "energy_rate": d.get("energy-rate") or None,
            "capacity": d.get("capacity") or None,
            "technology": d.get("technology") or None,
        })
    return {"devices": out}


def battery_details():
    try:
        return parse_upower(run(["upower", "-d"], timeout=8).stdout)
    except (OSError, subprocess.TimeoutExpired):
        return {"devices": [], "error": "upower"}


# ---------- privacidade ----------
def parse_pw_dump(objects):
    mic, camera, screen = [], [], []
    for o in objects or []:
        if o.get("type") != "PipeWire:Interface:Node":
            continue
        props = (o.get("info") or {}).get("props") or {}
        cls = props.get("media.class", "")
        name = (props.get("application.name") or props.get("node.name")
                or "")
        if cls == "Stream/Input/Audio" and name:
            mic.append(name)
        elif cls == "Stream/Input/Video" and name:
            camera.append(name)
        elif cls == "Video/Source" and "xdp" in (
                props.get("node.name") or ""):
            screen.append(name or props.get("node.name"))
    return {"mic_apps": sorted(set(mic)),
            "camera_apps": sorted(set(camera)),
            "screen_apps": sorted(set(screen))}


def privacy():
    try:
        data = json.loads(run(["pw-dump"], timeout=8).stdout or "[]")
        return parse_pw_dump(data)
    except (OSError, subprocess.TimeoutExpired, ValueError):
        return {"mic_apps": [], "camera_apps": [], "screen_apps": [],
                "error": "pw-dump"}


# ---------- lembretes e pins (estado local da Sirius) ----------
def reminders(cmd, args):
    items = load_json_file("reminders.json", [])
    if cmd == "add" and len(args) >= 2:
        items.append({"id": uuid.uuid4().hex[:8], "date": args[0],
                      "text": " ".join(args[1:])[:200]})
        save_json_file("reminders.json", items)
    elif cmd == "delete" and args:
        items = [i for i in items if i.get("id") != args[0]]
        save_json_file("reminders.json", items)
    return {"reminders": sorted(items, key=lambda i: i.get("date", ""))}


def clipboard_pins(cmd, args):
    pins = load_json_file("clipboard-pins.json", [])
    if cmd == "toggle" and args:
        text = " ".join(args)
        pins = [p for p in pins if p != text] if text in pins \
            else [text] + pins
        save_json_file("clipboard-pins.json", pins[:20])
    return {"pins": pins}


def simple_action(args):
    try:
        r = run(args, timeout=20)
        return {"ok": r.returncode == 0,
                "error": (r.stderr or r.stdout).strip()[:200]
                if r.returncode != 0 else ""}
    except (OSError, subprocess.TimeoutExpired) as e:
        return {"ok": False, "error": str(e)[:200]}


def main(argv):
    if len(argv) < 2:
        emit({"error": "usage"})
        return 2
    cmd, args = argv[1], argv[2:]
    if cmd == "audio-devices":
        emit(audio_devices())
    elif cmd == "audio-set-default" and len(args) >= 2:
        kind = "set-default-sink" if args[0] == "sink" \
            else "set-default-source"
        emit(simple_action(["pactl", kind, args[1]]))
    elif cmd == "network-details":
        emit(network_details())
    elif cmd == "network-saved":
        emit(network_saved())
    elif cmd == "network-forget" and args:
        emit(simple_action(["nmcli", "connection", "delete", args[0]]))
    elif cmd == "network-disconnect" and args:
        emit(simple_action(["nmcli", "device", "disconnect", args[0]]))
    elif cmd == "bluetooth-info":
        emit(bluetooth_info(args))
    elif cmd == "weather" and args:
        emit(weather(args[0], args[1] if len(args) > 1 else "pt"))
    elif cmd == "battery-details":
        emit(battery_details())
    elif cmd == "privacy":
        emit(privacy())
    elif cmd == "reminders":
        emit(reminders(args[0] if args else "list", args[1:]))
    elif cmd == "clipboard-pins":
        emit(clipboard_pins(args[0] if args else "list", args[1:]))
    else:
        emit({"error": "unknown"})
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
