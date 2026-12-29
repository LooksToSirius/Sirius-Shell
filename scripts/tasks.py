#!/usr/bin/env python3
"""Gerenciador de tarefas da Sirius: dados reais de /proc, sem ps/top.

Modos:
  stream [--shell-pid N]   uma linha JSON por segundo ate ser morto
                           (a shell so roda isso com a janela aberta)
  kill PID SINAL [--starttime T] [--confirmed]
                           SIGTERM/SIGKILL com protecao aos criticos

CPU% de processo e fracao da capacidade total (soma ~ CPU total),
como no Windows. Memoria e RSS de /proc/<pid>/status.
"""
import json
import os
import re
import signal
import sys
import time

CLK = os.sysconf("SC_CLK_TCK")
# Matar qualquer um destes derruba a sessao; exige confirmacao
# explicita na UI (--confirmed) e mesmo assim nunca o PID 1.
PROTECTED = {
    "systemd", "init", "Hyprland", "hyprland", "pipewire", "wireplumber",
    "dbus-daemon", "dbus-broker", "qs", "quickshell", "sddm", "gdm",
    "Xorg", "Xwayland", "systemd-logind", "systemd-udevd",
    "NetworkManager", "polkitd", "rtkit-daemon",
}


def read_cpu_total():
    with open("/proc/stat") as f:
        parts = f.readline().split()[1:]
    vals = [int(x) for x in parts]
    idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
    return sum(vals), idle


def read_mem():
    total = avail = 0
    with open("/proc/meminfo") as f:
        for line in f:
            if line.startswith("MemTotal:"):
                total = int(line.split()[1]) * 1024
            elif line.startswith("MemAvailable:"):
                avail = int(line.split()[1]) * 1024
            if total and avail:
                break
    return total, total - avail


def _read_int(path):
    try:
        with open(path) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return None


def _hwmon_temp_celsius(hwmon_dir):
    """Primeiro temp*_input plausivel de um diretorio hwmon, em C."""
    try:
        files = sorted(os.listdir(hwmon_dir))
    except OSError:
        return None
    for fn in files:
        if fn.startswith("temp") and fn.endswith("_input"):
            milli = _read_int(os.path.join(hwmon_dir, fn))
            if milli is not None and -50_000 <= milli <= 150_000:
                return round(milli / 1000.0, 1)
    return None


def read_gpu(drm_root="/sys/class/drm", hwmon_root="/sys/class/hwmon"):
    """GPU real do sysfs, ou None se a maquina nao expoe nada.

    Ocupacao (gpu_busy_percent) nem toda maquina expoe -- no PS4 do
    Rafael, amdgpu.dpm=0 e o arquivo nao existe. VRAM/GTT
    (mem_info_*) e temperatura do hwmon do dispositivo sao reais
    mesmo sem ocupacao; a UI rotula cada numero pelo que ele e,
    nunca finge ocupacao a partir de VRAM.
    """
    try:
        cards = sorted(c for c in os.listdir(drm_root)
                       if re.fullmatch(r"card\d+", c))
    except OSError:
        cards = []
    best = None
    for card in cards:
        dev = os.path.join(drm_root, card, "device")
        busy = _read_int(os.path.join(dev, "gpu_busy_percent"))
        vram_used = _read_int(os.path.join(dev, "mem_info_vram_used"))
        vram_total = _read_int(os.path.join(dev, "mem_info_vram_total"))
        gtt_used = _read_int(os.path.join(dev, "mem_info_gtt_used"))
        gtt_total = _read_int(os.path.join(dev, "mem_info_gtt_total"))
        temp = None
        hw = os.path.join(dev, "hwmon")
        try:
            for name in sorted(os.listdir(hw)):
                temp = _hwmon_temp_celsius(os.path.join(hw, name))
                if temp is not None:
                    break
        except OSError:
            pass
        if busy is None and vram_total is None and temp is None:
            continue
        cand = {
            "card": card,
            "busy": busy,
            "vram_used": vram_used, "vram_total": vram_total,
            "vram_pct": (round(100.0 * vram_used / vram_total, 1)
                         if vram_used is not None and vram_total else None),
            "gtt_used": gtt_used, "gtt_total": gtt_total,
            "gtt_pct": (round(100.0 * gtt_used / gtt_total, 1)
                        if gtt_used is not None and gtt_total else None),
            "temp_c": temp,
        }
        # Prefere a placa com ocupacao/VRAM (a de verdade) sobre um
        # card auxiliar que so expoe temperatura.
        score = (busy is not None) + (vram_total is not None)
        if best is None or score > best[0]:
            best = (score, cand)
    if best is not None:
        gpu = best[1]
    else:
        gpu = None
    if gpu is not None and gpu["temp_c"] is None:
        # Fallback: hwmon global do driver (amdgpu/radeon) quando o
        # dispositivo nao pendura o proprio hwmon.
        try:
            for name in sorted(os.listdir(hwmon_root)):
                d = os.path.join(hwmon_root, name)
                try:
                    with open(os.path.join(d, "name")) as f:
                        chip = f.read().strip()
                except OSError:
                    continue
                if chip in ("amdgpu", "radeon"):
                    gpu["temp_c"] = _hwmon_temp_celsius(d)
                    if gpu["temp_c"] is not None:
                        break
        except OSError:
            pass
    return gpu


def proc_info(pid):
    """(nome, ppid, ticks, starttime, rss, exe, cmdline) ou None."""
    try:
        with open(f"/proc/{pid}/stat", "rb") as f:
            raw = f.read()
        lpar, rpar = raw.index(b"("), raw.rindex(b")")
        name = raw[lpar + 1:rpar].decode(errors="replace")
        rest = raw[rpar + 2:].split()
        ppid = int(rest[1])
        ticks = int(rest[11]) + int(rest[12])      # utime + stime
        starttime = int(rest[19])
        rss = 0
        with open(f"/proc/{pid}/status") as f:
            for line in f:
                if line.startswith("VmRSS:"):
                    rss = int(line.split()[1]) * 1024
                    break
        try:
            exe = os.readlink(f"/proc/{pid}/exe")
        except OSError:
            exe = ""
        try:
            with open(f"/proc/{pid}/cmdline", "rb") as f:
                cmd = f.read().replace(b"\0", b" ").decode(
                    errors="replace").strip()
        except OSError:
            cmd = ""
        return name, ppid, ticks, starttime, rss, exe, cmd
    except (OSError, ValueError, IndexError):
        return None


def snapshot(prev, prev_total, shell_pid):
    total, idle = read_cpu_total()
    mem_total, mem_used = read_mem()
    dtotal = total - prev_total
    procs, cur = [], {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        info = proc_info(pid)
        if info is None:
            continue
        name, ppid, ticks, starttime, rss, exe, cmd = info
        if ppid == 0 and not cmd:
            continue  # thread do kernel
        cur[pid] = (ticks, starttime)
        cpu = 0.0
        old = prev.get(pid)
        if old and old[1] == starttime and dtotal > 0:
            cpu = max(0.0, (ticks - old[0]) / dtotal * 100.0)
        procs.append({
            "pid": pid, "ppid": ppid, "name": name, "exe": exe,
            "cmd": cmd, "rss": rss, "cpu": round(cpu, 1),
            "starttime": starttime,
            "protected": name in PROTECTED or pid == shell_pid or pid == 1,
        })
    cpu_total = 0.0
    if dtotal > 0 and prev_total:
        cpu_total = round(max(0.0, (1 - (idle - snapshot.prev_idle)
                                    / dtotal) * 100.0), 1)
    snapshot.prev_idle = idle
    return {
        "cpuTotal": cpu_total, "memTotal": mem_total,
        "memUsed": mem_used, "gpu": read_gpu(), "procs": procs,
    }, cur, total


snapshot.prev_idle = 0


def stream(shell_pid):
    prev, prev_total = {}, 0
    while True:
        data, prev, prev_total = snapshot(prev, prev_total, shell_pid)
        sys.stdout.write(json.dumps(data) + "\n")
        sys.stdout.flush()
        time.sleep(1.0)


def do_kill(pid, sig_name, starttime, confirmed, shell_pid):
    info = proc_info(pid)
    if info is None:
        print(json.dumps({"ok": False, "error": "gone"}))
        return 1
    name, ppid, ticks, started, rss, exe, cmd = info
    if starttime is not None and started != starttime:
        print(json.dumps({"ok": False, "error": "pid-reused"}))
        return 1
    if pid == 1 or (ppid == 0 and not cmd):
        print(json.dumps({"ok": False, "error": "blocked", "name": name}))
        return 1
    protected = name in PROTECTED or pid == shell_pid
    if protected and not confirmed:
        print(json.dumps({"ok": False, "error": "protected",
                          "name": name}))
        return 1
    sig = signal.SIGKILL if sig_name == "KILL" else signal.SIGTERM
    try:
        os.kill(pid, sig)
    except ProcessLookupError:
        print(json.dumps({"ok": False, "error": "gone"}))
        return 1
    except PermissionError:
        print(json.dumps({"ok": False, "error": "permission",
                          "name": name}))
        return 1
    print(json.dumps({"ok": True, "name": name, "signal": sig_name}))
    return 0


def main(argv):
    if not argv:
        return 2
    shell_pid = 0
    if "--shell-pid" in argv:
        i = argv.index("--shell-pid")
        shell_pid = int(argv[i + 1])
        del argv[i:i + 2]
    if argv[0] == "stream":
        try:
            stream(shell_pid)
        except (BrokenPipeError, KeyboardInterrupt):
            pass
        return 0
    if argv[0] == "kill" and len(argv) >= 3:
        starttime = None
        if "--starttime" in argv:
            i = argv.index("--starttime")
            starttime = int(argv[i + 1])
        return do_kill(int(argv[1]), argv[2], starttime,
                       "--confirmed" in argv, shell_pid)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
