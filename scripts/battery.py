#!/usr/bin/env python3
"""Baterias reais da Sirius: notebook, dispositivos e celular.

Fontes, nesta ordem de confianca (dedupe entre elas):
  1. UPower (notebook, UPS, controle/fone/mouse/teclado que o
     sistema expoe). O DisplayDevice composto NUNCA entra: num PC
     de mesa ele e um fantasma em 0% com icone battery-missing, e
     bateria ausente nao e bateria critica.
  2. /sys/class/power_supply (hidpp da Logitech, DualShock e
     afins com scope=Device; BAT* com scope=System e notebook).
  3. Bluetooth (bluetoothctl info: Battery Percentage + Icon).
  4. KDE Connect (celular/tablet pareado e alcancavel).

Saida: uma linha JSON {"devices": [...], "main": id|null}.
main e a bateria do notebook (power supply + tipo battery);
dispositivo nenhum vira main, mesmo sendo o unico da lista.
Nada inventado: percentual que a fonte nao expoe nao aparece.
"""
import json
import os
import re
import subprocess
import sys

KINDS = ("laptop", "phone", "tablet", "headphones", "headset",
         "gamepad", "mouse", "keyboard", "watch", "ups", "device")


def run(args, timeout=8):
    return subprocess.run(args, capture_output=True, text=True,
                          timeout=timeout)


def _pct(value):
    try:
        return max(0, min(100, int(round(float(
            str(value).strip().rstrip("%"))))))
    except (TypeError, ValueError):
        return None


def _state(raw, charging=None):
    s = str(raw or "").strip().lower().replace("_", "-")
    if s in ("charging", "discharging", "full", "pending-charge",
             "pending-discharge", "not-charging", "empty"):
        return s
    if charging is True:
        return "charging"
    if charging is False:
        return "discharging"
    return "unknown"


def kind_from(text, default="device"):
    t = str(text or "").lower()
    rules = [
        ("laptop", ("laptop", "notebook", "computer", "bat0", "bat1",
                    "battery_bat")),
        ("phone", ("phone", "smartphone", "iphone", "android",
                   "galaxy", "pixel", "moto ")),
        ("tablet", ("tablet", "ipad")),
        ("headphones", ("headphone", "earbud", "airpod", "buds")),
        ("headset", ("headset", "head-set")),
        ("gamepad", ("gamepad", "controller", "dualshock", "dualsense",
                     "xbox", "joy-con", "input-gaming", "pro controller")),
        ("mouse", ("mouse", "input-mouse", "mx master", "mx anywhere")),
        ("keyboard", ("keyboard", "input-keyboard")),
        ("watch", ("watch", "smartwatch")),
        ("ups", ("ups", "uninterruptible")),
    ]
    for kind, needles in rules:
        if any(n in t for n in needles):
            return kind
    return default


def _device(**kw):
    d = {
        "id": kw.get("id") or "",
        "name": (kw.get("name") or "").strip(),
        "kind": kw.get("kind") if kw.get("kind") in KINDS else "device",
        "source": kw.get("source") or "",
        "pct": kw.get("pct"),
        "state": _state(kw.get("state"), kw.get("charging")),
        "main": bool(kw.get("main")),
        "model": kw.get("model") or None,
        "vendor": kw.get("vendor") or None,
        "native": kw.get("native") or None,
        "time_to_empty": kw.get("time_to_empty") or None,
        "time_to_full": kw.get("time_to_full") or None,
        "energy_rate": kw.get("energy_rate") or None,
        "capacity": kw.get("capacity") or None,
        "technology": kw.get("technology") or None,
        "warning_level": kw.get("warning_level") or None,
    }
    d["charging"] = d["state"] == "charging"
    if not d["name"]:
        d["name"] = d["model"] or d["native"] or d["id"].rsplit("/", 1)[-1]
    return d


# ---------- UPower ----------
def parse_upower(text):
    """upower -d -> dispositivos reais (sem DisplayDevice)."""
    blocks, cur = [], None
    for line in (text or "").splitlines():
        if line.startswith("Device:"):
            if cur:
                blocks.append(cur)
            cur = {"device": line.split(":", 1)[1].strip(), "_type": ""}
            continue
        if cur is None:
            continue
        stripped = line.strip()
        # Secao do tipo: linha indentada de uma palavra so
        # ("  battery", "  headset", "  unknown", "  line-power").
        if re.fullmatch(r"[a-z][a-z-]*", stripped) and ":" not in line:
            cur["_type"] = stripped
            continue
        if ":" in line:
            k, v = line.split(":", 1)
            cur[k.strip()] = v.strip()
    if cur:
        blocks.append(cur)

    out = []
    for d in blocks:
        base = d["device"].rsplit("/", 1)[-1]
        if base == "DisplayDevice":
            continue  # composto: fantasma 0% em desktop
        if d.get("_type") in ("line-power", "unknown", ""):
            # Sem tipo conhecido so entra se for BAT* explicito.
            if not re.search(r"battery_BAT\d+$", base):
                continue
        if str(d.get("present", "yes")).lower() == "no":
            continue
        pct = _pct(d.get("percentage"))
        if pct is None:
            continue
        power_supply = str(d.get("power supply", "")).lower() == "yes"
        typ = d.get("_type") or ""
        native = d.get("native-path", "")
        main = power_supply and (typ == "battery"
                                 or bool(re.match(r"BAT\d+$", native)))
        if main:
            kind = "laptop"
        elif typ == "ups":
            kind = "ups"
        elif typ in ("phone", "tablet", "headset", "mouse",
                     "keyboard", "computer"):
            kind = {"computer": "laptop"}.get(typ, typ)
        else:
            kind = kind_from(" ".join([base, native, d.get("model", ""),
                                       d.get("icon-name", "")]))
        out.append(_device(
            id="upower:" + d["device"], name=d.get("model", ""),
            kind=kind, source="upower", pct=pct, state=d.get("state"),
            main=main, model=d.get("model"), vendor=d.get("vendor"),
            native=native or base,
            time_to_empty=d.get("time to empty"),
            time_to_full=d.get("time to full"),
            energy_rate=d.get("energy-rate"),
            capacity=d.get("capacity"),
            technology=d.get("technology"),
            warning_level=d.get("warning-level")))
    return out


def upower_devices():
    try:
        return parse_upower(run(["upower", "-d"]).stdout)
    except (OSError, subprocess.TimeoutExpired):
        return []


# ---------- sysfs power_supply ----------
def sysfs_devices(root="/sys/class/power_supply"):
    out = []
    try:
        names = sorted(os.listdir(root))
    except OSError:
        return out
    for name in names:
        base = os.path.join(root, name)

        def read(field):
            try:
                with open(os.path.join(base, field),
                          encoding="utf-8", errors="ignore") as f:
                    return f.read().strip()
            except OSError:
                return ""

        if read("type") != "Battery":
            continue
        if read("present") == "0":
            continue
        pct = _pct(read("capacity"))
        if pct is None:
            continue
        scope = read("scope") or "System"
        model = read("model_name")
        main = scope == "System" and bool(re.match(r"BAT\d+$", name))
        kind = "laptop" if main else kind_from(
            " ".join([name, model, read("manufacturer")]))
        health = None
        full, design = read("charge_full"), read("charge_full_design")
        if full.isdigit() and design.isdigit() and int(design) > 0:
            health = "%.1f%%" % (100.0 * int(full) / int(design))
        out.append(_device(
            id="sysfs:" + name, name=model, kind=kind, source="sysfs",
            pct=pct, state=read("status"), main=main, model=model,
            vendor=read("manufacturer"), native=name,
            capacity=health, technology=read("technology")))
    return out


# ---------- Bluetooth ----------
def parse_bt_info(text):
    info = {"connected": False, "battery": None, "alias": "",
            "icon": ""}
    for line in (text or "").splitlines():
        s = line.strip()
        if s.startswith("Alias:"):
            info["alias"] = s.split(":", 1)[1].strip()
        elif s.startswith("Connected:"):
            info["connected"] = s.endswith("yes")
        elif s.startswith("Icon:"):
            info["icon"] = s.split(":", 1)[1].strip()
        elif s.startswith("Battery Percentage:"):
            tail = s.rsplit("(", 1)[-1].rstrip(")")
            info["battery"] = _pct(tail)
    return info


def bluetooth_devices():
    try:
        listed = run(["bluetoothctl", "devices", "Connected"]).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []
    out = []
    for line in listed.splitlines():
        m = re.match(r"Device\s+([0-9A-Fa-f:]{17})\s*(.*)$", line.strip())
        if not m:
            continue
        mac, listed_name = m.group(1), m.group(2).strip()
        try:
            info = parse_bt_info(
                run(["bluetoothctl", "info", mac]).stdout)
        except (OSError, subprocess.TimeoutExpired):
            continue
        if not info["connected"] or info["battery"] is None:
            continue
        name = info["alias"] or listed_name or mac
        out.append(_device(
            id="bluetooth:" + mac, name=name,
            kind=kind_from(info["icon"] + " " + name),
            source="bluetooth", pct=info["battery"], native=mac))
    return out


# ---------- KDE Connect (celular) ----------
def _busctl_json(args):
    out = run(["busctl", "--user", "--json=short"] + args).stdout
    return json.loads(out)


def _variant_props(data):
    props = {}
    for item in data or []:
        if isinstance(item, dict):
            for key, val in item.items():
                if isinstance(val, dict) and "data" in val:
                    props[key] = val["data"]
    return props


def kdeconnect_devices():
    try:
        ids = _busctl_json(
            ["call", "org.kde.kdeconnect", "/modules/kdeconnect",
             "org.kde.kdeconnect.daemon", "devices", "bb",
             "true", "true"])["data"][0]
    except Exception:
        return []
    out = []
    for dev_id in ids or []:
        path = "/modules/kdeconnect/devices/" + dev_id
        try:
            meta = _variant_props(_busctl_json(
                ["call", "org.kde.kdeconnect", path,
                 "org.freedesktop.DBus.Properties", "GetAll", "s",
                 "org.kde.kdeconnect.device"])["data"])
            bat = _variant_props(_busctl_json(
                ["call", "org.kde.kdeconnect", path + "/battery",
                 "org.freedesktop.DBus.Properties", "GetAll", "s",
                 "org.kde.kdeconnect.device.battery"])["data"])
        except Exception:
            continue
        if not meta.get("isReachable") or not bat.get("hasBattery"):
            continue
        pct = _pct(bat.get("charge"))
        if pct is None:
            continue
        kind = {"phone": "phone", "tablet": "tablet"}.get(
            str(meta.get("type", "")).lower(), "phone")
        out.append(_device(
            id="kdeconnect:" + dev_id, name=meta.get("name", ""),
            kind=kind, source="kdeconnect", pct=pct,
            charging=bool(bat.get("isCharging")), native=dev_id))
    return out


# ---------- juncao ----------
def _norm_name(name):
    return re.sub(r"[^a-z0-9]+", "", str(name or "").lower())


def _mac_of(device):
    text = " ".join([device.get("id", ""), device.get("native") or ""])
    m = re.search(r"([0-9A-Fa-f]{2}[:_]){5}[0-9A-Fa-f]{2}", text)
    return m.group(0).replace("_", ":").upper() if m else ""


def merge(groups):
    """Dedupe: mesmo MAC ou mesmo nome normalizado = mesmo aparelho.

    A fonte mais rica (primeira da lista) vence; campos de detalhe
    que faltam nela sao herdados da duplicata.
    """
    out = []
    for group in groups:
        for dev in group:
            twin = None
            for kept in out:
                same_mac = _mac_of(dev) and _mac_of(dev) == _mac_of(kept)
                same_name = (_norm_name(dev["name"])
                             and _norm_name(dev["name"])
                             == _norm_name(kept["name"])
                             and dev["kind"] == kept["kind"])
                same_native = (dev.get("native")
                               and dev["native"] == kept.get("native"))
                if same_mac or same_name or same_native:
                    twin = kept
                    break
            if twin is None:
                out.append(dev)
            else:
                for field in ("time_to_empty", "time_to_full",
                              "energy_rate", "capacity", "technology",
                              "vendor", "model", "warning_level"):
                    if not twin.get(field) and dev.get(field):
                        twin[field] = dev[field]
                twin["main"] = twin["main"] or dev["main"]
    # Notebook primeiro, depois o menor percentual (quem pede
    # atencao), nome como desempate estavel.
    out.sort(key=lambda d: (not d["main"], d["pct"],
                            d["name"].lower()))
    return out


def collect():
    devices = merge([upower_devices(), sysfs_devices(),
                     bluetooth_devices(), kdeconnect_devices()])
    main = next((d["id"] for d in devices if d["main"]), None)
    return {"devices": devices, "main": main}


def main(argv):
    if len(argv) > 1 and argv[1] not in ("list", "details"):
        print(json.dumps({"error": "usage"}))
        return 2
    print(json.dumps(collect(), ensure_ascii=False), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
