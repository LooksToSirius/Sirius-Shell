#!/usr/bin/env python3
"""Busca de redes Wi-Fi da Sirius: rescan de verdade, com espera.

O painel antigo pedia `nmcli device wifi rescan` com o erro engolido
e listava 1s depois: a lista vinha do cache velho do NetworkManager,
que so guarda a rede conectada. Aqui o rescan e pedido, o resultado
e aguardado por polling da listagem (sem --rescan, pra nao disparar
outra busca) e cada etapa sai como uma linha JSON:

  {"state": "scanning", "networks": [...]}  durante a busca
  {"state": "done",     "networks": [...]}  busca concluida
  {"state": "denied",   "networks": [...]}  rescan negado (polkit):
                                            lista o que o cache tem,
                                            mas declara a negacao
  {"state": "error",    "networks": [...]}  nmcli indisponivel/falhou

Redes deduplicadas por SSID (melhor sinal vence, banda dele fica),
conectada primeiro, depois por sinal. SSID vazio = rede oculta,
deduplicada por BSSID e marcada com ssid "".
"""
import json
import subprocess
import sys
import time

FIELDS = "IN-USE,SSID,SIGNAL,SECURITY,FREQ,BSSID"
POLL_S = 0.8
TIMEOUT_S = 12.0
MIN_WAIT_S = 2.4


def band_of(freq_mhz):
    try:
        f = int(freq_mhz)
    except (TypeError, ValueError):
        return ""
    if 2400 <= f < 2500:
        return "2.4 GHz"
    if 4900 <= f < 5900:
        return "5 GHz"
    if 5900 <= f < 7200:
        return "6 GHz"
    return ""


def split_terse(line):
    """nmcli -t escapa ':' e '\\' com barra invertida."""
    out, cur, i = [], "", 0
    while i < len(line):
        c = line[i]
        if c == "\\" and i + 1 < len(line):
            cur += line[i + 1]
            i += 2
        elif c == ":":
            out.append(cur)
            cur = ""
            i += 1
        else:
            cur += c
            i += 1
    out.append(cur)
    return out


def parse_list(text):
    nets = {}
    for line in text.splitlines():
        if not line.strip():
            continue
        p = split_terse(line)
        while len(p) < 6:
            p.append("")
        ssid = p[1].strip()
        try:
            signal = int(p[2])
        except ValueError:
            signal = 0
        net = {
            "ssid": ssid,
            "signal": signal,
            "security": p[3].strip(),
            "band": band_of(p[4]),
            "connected": p[0].strip() == "*",
            "hidden": ssid == "",
        }
        key = ssid if ssid else "bssid:" + p[5].strip()
        prev = nets.get(key)
        if prev is None or net["connected"] or (
                not prev["connected"] and signal > prev["signal"]):
            nets[key] = net
    out = sorted(nets.values(),
                 key=lambda n: (not n["connected"], -n["signal"], n["ssid"]))
    return out[:24]


def nmcli(args, timeout=20):
    return subprocess.run(["nmcli"] + args, capture_output=True,
                          text=True, timeout=timeout)


def list_networks():
    r = nmcli(["-t", "-f", FIELDS, "device", "wifi", "list",
               "--rescan", "no"])
    if r.returncode != 0:
        return None
    return parse_list(r.stdout)


def emit(state, networks):
    print(json.dumps({"state": state, "networks": networks or []}),
          flush=True)


def main():
    try:
        r = nmcli(["device", "wifi", "rescan"])
    except (OSError, subprocess.TimeoutExpired):
        emit("error", [])
        return
    if r.returncode != 0:
        err = (r.stderr + r.stdout).lower()
        denied = any(w in err for w in
                     ("not authorized", "permission", "polkit",
                      "não autorizado", "nao autorizado"))
        emit("denied" if denied else "error", list_networks())
        return
    start = time.monotonic()
    last, stable = None, 0
    while True:
        nets = list_networks()
        if nets is None:
            emit("error", last)
            return
        elapsed = time.monotonic() - start
        sig = [(n["ssid"], n["connected"]) for n in nets]
        stable = stable + 1 if sig == last else 0
        last = sig
        if elapsed >= TIMEOUT_S or (elapsed >= MIN_WAIT_S and stable >= 2):
            emit("done", nets)
            return
        emit("scanning", nets)
        time.sleep(POLL_S)


if __name__ == "__main__":
    main()
