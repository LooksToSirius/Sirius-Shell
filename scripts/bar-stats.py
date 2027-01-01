#!/usr/bin/env python3
"""Estatisticas da barra: um processo so, 1 linha JSON por segundo.

Antes a barra spawnava sh + 3 awk + cat a cada segundo pra ler
/proc/stat, /proc/meminfo e sysfs da GPU. Num PS4 isso e fork/exec
continuo so pra mostrar tres numeros. Aqui o processo nasce com o
widget visivel, le os arquivos direto e morre com ele.

CPU e delta entre ticks (primeira linha cpu=null, sem inventar).
GPU: ocupacao quando o driver expoe gpu_busy_percent; sem ela
(PS4, amdgpu.dpm=0), VRAM rotulada VRAM. Sem fonte, gpu=null.
"""
import glob
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import battery as battery_mod  # noqa: E402


def read_cpu():
    try:
        with open("/proc/stat") as f:
            p = f.readline().split()
        vals = [int(x) for x in p[1:]]
        return vals[3] + (vals[4] if len(vals) > 4 else 0), sum(vals)
    except (OSError, ValueError, IndexError):
        return None


def read_ram_pct():
    total = avail = None
    try:
        with open("/proc/meminfo") as f:
            for line in f:
                if line.startswith("MemTotal:"):
                    total = int(line.split()[1])
                elif line.startswith("MemAvailable:"):
                    avail = int(line.split()[1])
                if total and avail:
                    break
    except (OSError, ValueError, IndexError):
        return None
    if not total or avail is None:
        return None
    return round((total - avail) / total * 100)


def gpu_paths():
    """Caminhos sysfs resolvidos uma vez, nao a cada tick."""
    busy = sorted(glob.glob("/sys/class/drm/card*/device/gpu_busy_percent"))
    if busy:
        return ("busy", busy[0], None)
    for total in sorted(glob.glob("/sys/class/drm/card*/device/mem_info_vram_total")):
        used = total.replace("mem_info_vram_total", "mem_info_vram_used")
        if os.path.exists(used):
            return ("vram", used, total)
    return (None, None, None)


def read_gpu(paths):
    kind, a, b = paths
    try:
        if kind == "busy":
            with open(a) as f:
                return f"{int(f.read().strip())}%"
        if kind == "vram":
            with open(a) as f:
                used = int(f.read().strip())
            with open(b) as f:
                total = int(f.read().strip())
            if total > 0:
                return f"VRAM {round(used / total * 100)}%"
    except (OSError, ValueError):
        return None
    return None


def main():
    paths = gpu_paths()
    prev = None
    tick = 0
    while True:
        cur = read_cpu()
        cpu = None
        if prev and cur and cur[1] > prev[1]:
            cpu = round(max(0.0, min(100.0,
                        100.0 * (1 - (cur[0] - prev[0]) / (cur[1] - prev[1])))))
        prev = cur
        out = {"cpu": cpu, "ram": read_ram_pct(),
               "gpu": read_gpu(paths)}
        # Bateria a cada 20 ticks neste processo residente: sem
        # spawn de python novo so pra ler percentual. Sem bateria
        # real a lista sai vazia e a barra esconde o icone.
        if tick % 20 == 0:
            try:
                out["battery"] = battery_mod.collect()["devices"]
            except Exception:
                out["battery"] = []
        tick += 1
        print(json.dumps(out), flush=True)
        time.sleep(1)


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
