#!/usr/bin/env python3
"""Sincroniza o tema fora da shell num processo so, em sequencia.

Antes, cada troca de paleta disparava quatro processos Python no
mesmo instante (apply-hypr com hyprctl reload inteiro, apply-kitty,
fastfetch e pywalfox com dois CLI), competindo com a animacao de
cor da shell, o shader animado e o analisador na Liverpool: a
troca travava. Agora a shell chama este script uma vez, com
prioridade baixa (nice), e cada passo e so escrita de arquivo ou
um aviso barato:

- borda das janelas: hyprctl eval, sem reload do Hyprland;
- Kitty: cores regeneradas, SIGUSR1 so se houver Kitty vivo e o
  conteudo mudou;
- fastfetch: cores reaplicadas, sem reescrever config igual;
- Firefox/Zen: cores e modo gravados, daemon avisado pelo socket
  (sem subir o CLI do pywalfox, ~1s com o navegador fechado);
- Spotify: paleta regenerada e refresh sem reiniciar, tambem em
  troca de preset/modo (antes so wallpaper sincronizava).

A paleta efetiva vem da shell pelo stdin (JSON), entao nenhum
passo reler settings.json/colors.json/Theme.qml nem corre atras
da gravacao da configuracao. Sem payload (uso manual), cada
gerador le do disco como antes.
"""
import importlib.util
import json
import os
import sys
import time

SHELL = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load(name):
    spec = importlib.util.spec_from_file_location(
        "sirius_" + name, os.path.join(SHELL, "scripts", name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def payload():
    try:
        raw = sys.stdin.read()
        data = json.loads(raw) if raw.strip() else {}
    except Exception:
        return None, {}
    pal = data.get("palette")
    if not isinstance(pal, dict) or not pal.get("primary") \
            or not pal.get("background"):
        pal = None
    return pal, data.get("config") or {}


def main():
    pal, overrides = payload()
    system = load("system")
    c = system.cfg()
    # Chaves que mudam junto com a paleta e podem ainda nao ter
    # chegado ao settings.json quando a sincronizacao comeca.
    for key in ("surfaceTone", "themeSource", "themePreset", "mode",
                "sysBorderMode", "sysTermTheme", "sysFastfetchArt",
                "sysFastfetchRandom", "sysFastfetchColor",
                "sysFirefoxDynamic", "sysZenDynamic",
                "sysChromiumDynamic", "sysSpicetifyTheme",
                "sysSpicetifyFollow"):
        if overrides.get(key) is not None:
            c[key] = overrides[key]

    steps = []

    def step(name, fn):
        start = time.perf_counter()
        try:
            fn()
        except Exception as e:  # um passo quebrado nao para os outros
            print("theme-sync %s falhou: %s" % (name, str(e)[:120]))
        steps.append("%s %.0fms" % (name, (time.perf_counter() - start) * 1000))

    if c.get("sysBorderMode", "tema") != "sistema":
        step("borda", lambda: system.apply_border_live(c, pal))
    if c.get("sysTermTheme") == "sirius":
        step("kitty", lambda: system.apply_kitty(c, pal))
    if (c.get("sysFastfetchArt") or c.get("sysFastfetchRandom")
            or c.get("sysTermTheme") == "sirius") \
            and c.get("sysFastfetchColor", "paleta") != "distro":
        step("fastfetch",
             lambda: load("fastfetch").apply_current(c, pal))
    if c.get("sysFirefoxDynamic", True) or c.get("sysZenDynamic", True) \
            or c.get("sysChromiumDynamic", True):
        step("navegador", lambda: load("pywalfox").sync(c=c, pal=pal))
    if c.get("sysSpicetifyTheme", "sirius") == "sirius" \
            and c.get("sysSpicetifyFollow", True):
        step("spotify", lambda: load("spicetify").sync(c, pal))

    print("theme-sync: " + " ".join(steps))
    return 0


if __name__ == "__main__":
    sys.exit(main())
