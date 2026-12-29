#!/usr/bin/env python3
"""Telemetria da Sirius: uma linha JSON por segundo, so com a aba aberta.

Uso: telemetry.py stream   (a shell mata o processo ao fechar a aba)

Tudo de fonte real: /proc/stat (CPU total e por nucleo, delta entre
ticks), cpufreq, /proc/meminfo, /proc/net/dev + rota padrao,
/proc/diskstats + statvfs da raiz, hwmon, /proc/loadavg, /proc/uptime,
/sys/class/drm (GPU: ocupacao quando exposta, VRAM/GTT, temperatura).
Sem fonte, o campo vai null -- a UI mostra indisponivel, nunca inventa.
"""
import json
import os
import re
import sys
import time


def read_stat():
    """{'cpu': (idle,total), 'cpu0': (...), ...} de /proc/stat."""
    out = {}
    try:
        with open("/proc/stat") as f:
            for line in f:
                if not line.startswith("cpu"):
                    break
                p = line.split()
                vals = [int(x) for x in p[1:]]
                idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
                out[p[0]] = (idle, sum(vals))
    except OSError:
        pass
    return out


def pct_delta(prev, cur):
    if not prev or not cur:
        return None
    dt = cur[1] - prev[1]
    if dt <= 0:
        return None
    v = 100.0 * (1 - (cur[0] - prev[0]) / dt)
    return round(max(0.0, min(100.0, v)), 1)


def read_freq_mhz():
    """Frequencia media dos nucleos em MHz, ou None sem cpufreq."""
    vals = []
    base = "/sys/devices/system/cpu"
    try:
        for name in sorted(os.listdir(base)):
            if not (name.startswith("cpu") and name[3:].isdigit()):
                continue
            for leaf in ("cpufreq/scaling_cur_freq", "cpufreq/cpuinfo_cur_freq"):
                try:
                    with open(os.path.join(base, name, leaf)) as f:
                        vals.append(int(f.read().strip()) / 1000.0)
                    break
                except (OSError, ValueError):
                    continue
    except OSError:
        return None
    return round(sum(vals) / len(vals)) if vals else None


def read_mem():
    want = {"MemTotal", "MemAvailable", "MemFree", "Cached", "Buffers",
            "SwapTotal", "SwapFree", "Shmem", "SReclaimable"}
    m = {}
    try:
        with open("/proc/meminfo") as f:
            for line in f:
                k, _, rest = line.partition(":")
                if k in want:
                    m[k] = int(rest.split()[0]) * 1024
    except (OSError, ValueError, IndexError):
        return None
    if not m.get("MemTotal"):
        return None
    total = m["MemTotal"]
    avail = m.get("MemAvailable", m.get("MemFree", 0))
    used = total - avail
    # Cache exibido = Cached + SReclaimable - Shmem (como o free -h).
    cache = max(0, m.get("Cached", 0) + m.get("SReclaimable", 0)
                - m.get("Shmem", 0))
    swap_total = m.get("SwapTotal", 0)
    return {
        "total": total, "used": used, "available": avail,
        "free": m.get("MemFree", 0), "cache": cache,
        "buffers": m.get("Buffers", 0),
        "pct": round(100.0 * used / total, 1),
        "swap_total": swap_total,
        "swap_used": swap_total - m.get("SwapFree", 0),
    }


def default_iface():
    best = None
    try:
        with open("/proc/net/route") as f:
            next(f, None)
            for line in f:
                p = line.split()
                if len(p) >= 8 and p[1] == "00000000" and p[0] != "lo":
                    metric = int(p[6])
                    if best is None or metric < best[1]:
                        best = (p[0], metric)
    except (OSError, ValueError):
        pass
    return best[0] if best else None


def read_net():
    """{iface: (rx_bytes, tx_bytes)} sem loopback."""
    out = {}
    try:
        with open("/proc/net/dev") as f:
            for line in f:
                if ":" not in line:
                    continue
                name, rest = line.split(":", 1)
                name = name.strip()
                if name == "lo":
                    continue
                p = rest.split()
                out[name] = (int(p[0]), int(p[8]))
    except (OSError, ValueError, IndexError):
        pass
    return out


def root_device():
    try:
        with open("/proc/mounts") as f:
            for line in f:
                p = line.split()
                if len(p) >= 2 and p[1] == "/" and p[0].startswith("/dev/"):
                    return os.path.basename(p[0])
    except OSError:
        pass
    return None


def disk_candidates(dev):
    """Particao -> disco pai, para casar com /proc/diskstats."""
    if not dev:
        return []
    cands = [dev]
    if dev.startswith(("nvme", "mmcblk")) and "p" in dev:
        cands.append(dev.rsplit("p", 1)[0])
    else:
        stripped = dev.rstrip("0123456789")
        if stripped and stripped != dev:
            cands.append(stripped)
    return cands


def read_diskstats():
    """{dev: (sectores_lidos, sectores_escritos)}."""
    out = {}
    try:
        with open("/proc/diskstats") as f:
            for line in f:
                p = line.split()
                if len(p) >= 10:
                    out[p[2]] = (int(p[5]), int(p[9]))
    except (OSError, ValueError):
        pass
    return out


def read_disk(prev, dt):
    try:
        st = os.statvfs("/")
        total = st.f_blocks * st.f_frsize
        free = st.f_bavail * st.f_frsize
        used = total - st.f_bfree * st.f_frsize
    except OSError:
        return None, prev
    dev = root_device()
    stats = read_diskstats()
    cur = None
    name = dev
    for cand in disk_candidates(dev):
        if cand in stats:
            cur = stats[cand]
            name = cand
            break
    read_bps = write_bps = None
    if prev and cur and dt > 0:
        # Setor do diskstats e sempre 512 bytes.
        read_bps = max(0, int((cur[0] - prev[0]) * 512 / dt))
        write_bps = max(0, int((cur[1] - prev[1]) * 512 / dt))
    return {
        "device": name, "total": total, "used": used, "free": free,
        "pct": round(100.0 * used / total, 1) if total else None,
        "read_bps": read_bps, "write_bps": write_bps,
    }, cur


def read_temps():
    out = []
    base = "/sys/class/hwmon"
    try:
        hwmons = sorted(os.listdir(base))
    except OSError:
        return out
    for hw in hwmons:
        d = os.path.join(base, hw)
        try:
            with open(os.path.join(d, "name")) as f:
                chip = f.read().strip()
        except OSError:
            chip = hw
        try:
            files = sorted(os.listdir(d))
        except OSError:
            continue
        for fn in files:
            if not (fn.startswith("temp") and fn.endswith("_input")):
                continue
            try:
                with open(os.path.join(d, fn)) as f:
                    milli = int(f.read().strip())
            except (OSError, ValueError):
                continue
            celsius = milli / 1000.0
            if not (-50 <= celsius <= 150):
                continue
            label = ""
            try:
                with open(os.path.join(d, fn.replace("_input", "_label"))) as f:
                    label = f.read().strip()
            except OSError:
                pass
            out.append({"name": label or chip,
                        "celsius": round(celsius, 1)})
            if len(out) >= 8:
                return out
    return out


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



def read_cpu_temp(hwmon_root="/sys/class/hwmon"):
    """Temperatura da CPU pelo hwmon do processador (k10temp no PS4),
    ou None sem sensor -- nunca reaproveita sensor de outro chip."""
    try:
        names = sorted(os.listdir(hwmon_root))
    except OSError:
        return None
    for name in names:
        d = os.path.join(hwmon_root, name)
        try:
            with open(os.path.join(d, "name")) as f:
                chip = f.read().strip()
        except OSError:
            continue
        if chip in ("k10temp", "zenpower", "coretemp", "cpu_thermal"):
            temp = _hwmon_temp_celsius(d)
            if temp is not None:
                return temp
    return None

def read_load():
    try:
        with open("/proc/loadavg") as f:
            p = f.read().split()
        running, threads = p[3].split("/")
        return {"load": [float(p[0]), float(p[1]), float(p[2])],
                "running": int(running), "threads": int(threads)}
    except (OSError, ValueError, IndexError):
        return {"load": None, "running": None, "threads": None}


def count_processes():
    try:
        return sum(1 for n in os.listdir("/proc") if n.isdigit())
    except OSError:
        return None


def read_uptime():
    try:
        with open("/proc/uptime") as f:
            return int(float(f.read().split()[0]))
    except (OSError, ValueError, IndexError):
        return None


def snapshot(prev, dt):
    stat = read_stat()
    cores = []
    for name in sorted((k for k in stat if k != "cpu"),
                       key=lambda k: int(k[3:])):
        cores.append(pct_delta(prev.get("stat", {}).get(name), stat[name]))
    net = read_net()
    iface = default_iface()
    if iface not in net:
        iface = max(net, key=lambda k: net[k][0] + net[k][1]) if net else None
    net_out = None
    if iface:
        rx, tx = net[iface]
        prev_net = prev.get("net")
        down = up = None
        if prev_net and prev.get("iface") == iface and dt > 0:
            down = max(0, int((rx - prev_net[0]) / dt))
            up = max(0, int((tx - prev_net[1]) / dt))
        net_out = {"iface": iface, "down_bps": down, "up_bps": up,
                   "rx_total": rx, "tx_total": tx}
    disk, disk_cur = read_disk(prev.get("disk"), dt)
    load = read_load()
    data = {
        "cpu": pct_delta(prev.get("stat", {}).get("cpu"), stat.get("cpu")),
        "cores": cores,
        "freq_mhz": read_freq_mhz(),
        "mem": read_mem(),
        "gpu": read_gpu(),
        "net": net_out,
        "disk": disk,
        "temps": read_temps(),
        "cpu_temp": read_cpu_temp(),
        "load": load["load"], "running": load["running"],
        "threads": load["threads"],
        "processes": count_processes(),
        "uptime": read_uptime(),
        "kernel": os.uname().sysname + " " + os.uname().release,
    }
    state = {"stat": stat, "net": net.get(iface) if iface else None,
             "iface": iface, "disk": disk_cur}
    return data, state


def stream():
    prev, last = {}, None
    while True:
        now = time.monotonic()
        dt = now - last if last else 0
        data, prev = snapshot(prev, dt)
        last = now
        sys.stdout.write(json.dumps(data) + "\n")
        sys.stdout.flush()
        time.sleep(1)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "stream":
        try:
            stream()
        except (BrokenPipeError, KeyboardInterrupt):
            pass
    else:
        print(__doc__.strip())
