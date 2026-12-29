#!/usr/bin/env python3
"""Emite {"pct":0..1} quando o brilho do backlight muda.

Um processo só lendo sysfs (250ms), no lugar de spawnar
brightnessctl a cada segundo. Sem backlight: emite
{"available":false} e sai.
"""
import glob
import json
import os
import sys
import time


def find_backlight(root="/sys/class/backlight"):
    for path in sorted(glob.glob(os.path.join(root, "*"))):
        if os.path.isfile(os.path.join(path, "brightness")) and \
                os.path.isfile(os.path.join(path, "max_brightness")):
            return path
    return None


def read_pct(path):
    with open(os.path.join(path, "brightness")) as f:
        cur = float(f.read().strip())
    with open(os.path.join(path, "max_brightness")) as f:
        mx = float(f.read().strip())
    if mx <= 0:
        return None
    return max(0.0, min(1.0, cur / mx))


def main():
    path = find_backlight()
    if not path:
        print(json.dumps({"available": False}), flush=True)
        return 0
    last = None
    while True:
        try:
            pct = read_pct(path)
        except OSError:
            print(json.dumps({"available": False}), flush=True)
            return 0
        if pct is not None and (last is None or abs(pct - last) > 0.001):
            print(json.dumps({"pct": pct}), flush=True)
            last = pct
        time.sleep(0.25)


if __name__ == "__main__":
    sys.exit(main())
