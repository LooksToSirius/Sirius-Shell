#!/usr/bin/env python3
"""Estado de Caps/Num Lock via LEDs do kernel (/sys/class/leds).

Stream: imprime uma linha JSON por mudanca (e uma inicial com
"initial": true, que a shell ignora pra nao pipocar no boot).
Poll leve de 150ms so nos arquivos brightness dos LEDs de teclado;
sem LED exposto, imprime {"available": false} e sai.
Varios teclados: ligado se qualquer LED correspondente estiver aceso.
"""
import json
import sys
import time
from pathlib import Path

LEDS = Path("/sys/class/leds")
POLL = 0.15


def led_files(kind, base=LEDS):
    if not base.is_dir():
        return []
    return sorted(p / "brightness" for p in base.iterdir()
                  if kind in p.name.lower())


def read_state(base=LEDS):
    state = {}
    for kind in ("capslock", "numlock"):
        files = led_files(kind, base)
        if not files:
            state[kind] = None
            continue
        on = False
        for f in files:
            try:
                if int(f.read_text().strip() or 0) > 0:
                    on = True
            except (OSError, ValueError):
                pass
        state[kind] = on
    return state


def main():
    state = read_state()
    if state["capslock"] is None and state["numlock"] is None:
        print(json.dumps({"available": False}), flush=True)
        return 0
    print(json.dumps({"available": True, "initial": True,
                      "caps": state["capslock"],
                      "num": state["numlock"]}), flush=True)
    while True:
        time.sleep(POLL)
        new = read_state()
        for kind, key in (("capslock", "caps"), ("numlock", "num")):
            if new[kind] is not None and new[kind] != state[kind]:
                print(json.dumps({"available": True, "changed": key,
                                  "caps": new["capslock"],
                                  "num": new["numlock"]}), flush=True)
        state = new


if __name__ == "__main__":
    sys.exit(main())
