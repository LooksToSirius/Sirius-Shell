#!/usr/bin/env python3
"""htop do widget de desktop: /proc real, sem inventar nada.

Imprime um JSON de uma linha: CPU total e por nucleo, memoria,
swap, load, uptime, tarefas e os processos que mais consomem
(CPU% no estilo htop: 100% = um nucleo cheio). CPU% exige delta,
entao le dois instantaneos separados por --interval (padrao
0.25s); o widget chama a cada 2s so com o desktop ligado e o
widget visivel. Campo que nao da pra saber volta vazio/-1 e o
widget mostra "—", nunca um chute.

Uso: htop.py [--interval 0.25] [--top 12]
"""
import argparse
import json
import os
import pwd
import time

CLK_TCK = os.sysconf("SC_CLK_TCK") if hasattr(os, "sysconf") else 100
PAGE_KB = (os.sysconf("SC_PAGE_SIZE") // 1024
           if hasattr(os, "sysconf") else 4)


def parse_cpu_lines(text):
    """{'cpu': (total, idle), 'cpu0': (...), ...} de /proc/stat."""
    out = {}
    for line in text.splitlines():
        parts = line.split()
        if not parts or not parts[0].startswith("cpu"):
            continue
        if parts[0] != "cpu" and not parts[0][3:].isdigit():
            continue
        try:
            vals = [int(x) for x in parts[1:9]]
        except ValueError:
            continue
        if len(vals) < 5:
            continue
        out[parts[0]] = (sum(vals), vals[3] + vals[4])
    return out


def cpu_percent(before, after):
    """% ocupada entre dois (total, idle); -1 sem delta valido."""
    if not before or not after:
        return -1.0
    dt = after[0] - before[0]
    if dt <= 0:
        return -1.0
    return max(0.0, min(100.0, 100.0 * (1.0 - (after[1] - before[1]) / dt)))


def parse_meminfo(text):
    """{chave: kB} de /proc/meminfo (so linhas com valor numerico)."""
    out = {}
    for line in text.splitlines():
        key, _, rest = line.partition(":")
        fields = rest.split()
        if fields and fields[0].isdigit():
            out[key.strip()] = int(fields[0])
    return out


def mem_block(mem, total_key, free_key):
    total = mem.get(total_key, 0)
    free = mem.get(free_key, 0)
    if total <= 0:
        return {"usedKb": 0, "totalKb": 0, "pct": -1.0}
    used = max(0, total - free)
    return {"usedKb": used, "totalKb": total,
            "pct": 100.0 * used / total}


def parse_proc_stat(text):
    """Campos de /proc/<pid>/stat; comm pode ter espacos/parenteses."""
    lparen = text.find("(")
    rparen = text.rfind(")")
    if lparen < 0 or rparen < lparen:
        return None
    try:
        pid = int(text[:lparen].strip())
    except ValueError:
        return None
    rest = text[rparen + 2:].split()
    if len(rest) < 22:
        return None
    try:
        # rest[0]=state(3) utime=14 stime=15 rss=24 (paginas)
        ticks = int(rest[11]) + int(rest[12])
        rss_pages = int(rest[21])
    except ValueError:
        return None
    return {"pid": pid, "comm": text[lparen + 1:rparen],
            "state": rest[0], "ticks": ticks,
            "rssKb": max(0, rss_pages) * PAGE_KB}


def read_processes(proc="/proc"):
    out = {}
    try:
        names = os.listdir(proc)
    except OSError:
        return out
    for name in names:
        if not name.isdigit():
            continue
        base = os.path.join(proc, name)
        try:
            with open(os.path.join(base, "stat"), encoding="utf-8",
                      errors="replace") as fh:
                info = parse_proc_stat(fh.read())
        except OSError:
            continue
        if not info:
            continue
        info["uid"] = -1
        info["command"] = info["comm"]
        try:
            with open(os.path.join(base, "status"), encoding="utf-8",
                      errors="replace") as fh:
                for line in fh:
                    if line.startswith("Uid:"):
                        info["uid"] = int(line.split()[1])
                        break
        except (OSError, ValueError, IndexError):
            pass
        try:
            with open(os.path.join(base, "cmdline"), "rb") as fh:
                raw = fh.read().split(b"\0")
            argv = [a.decode("utf-8", "replace") for a in raw if a]
            if argv:
                info["command"] = " ".join(argv)
        except OSError:
            pass
        out[info["pid"]] = info
    return out


_users = {}


def user_name(uid):
    if uid < 0:
        return ""
    if uid not in _users:
        try:
            _users[uid] = pwd.getpwuid(uid).pw_name
        except (KeyError, OverflowError):
            _users[uid] = str(uid)
    return _users[uid]


def read_text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def collect(interval=0.25, top=12, proc="/proc", sleep=time.sleep):
    cpu_before = parse_cpu_lines(read_text(os.path.join(proc, "stat")))
    procs_before = read_processes(proc)
    if interval > 0:
        sleep(interval)
    cpu_after = parse_cpu_lines(read_text(os.path.join(proc, "stat")))
    procs_after = read_processes(proc)
    mem = parse_meminfo(read_text(os.path.join(proc, "meminfo")))

    cores = []
    idx = 0
    while f"cpu{idx}" in cpu_after:
        cores.append(round(cpu_percent(cpu_before.get(f"cpu{idx}"),
                                       cpu_after[f"cpu{idx}"]), 1))
        idx += 1

    mem_total = mem.get("MemTotal", 0)
    processes = []
    for pid, info in procs_after.items():
        before = procs_before.get(pid)
        cpu_pct = 0.0
        if before and interval > 0:
            delta = info["ticks"] - before["ticks"]
            if delta > 0:
                cpu_pct = 100.0 * delta / (interval * CLK_TCK)
        processes.append({
            "pid": pid,
            "user": user_name(info["uid"]),
            "cpu": round(cpu_pct, 1),
            "mem": round(100.0 * info["rssKb"] / mem_total, 1)
                   if mem_total > 0 else 0.0,
            "rssKb": info["rssKb"],
            "state": info["state"],
            "command": info["command"],
        })
    processes.sort(key=lambda p: (p["cpu"], p["mem"]), reverse=True)

    load = []
    try:
        load = [round(x, 2) for x in os.getloadavg()]
    except OSError:
        pass
    uptime = -1
    fields = read_text(os.path.join(proc, "uptime")).split()
    if fields:
        try:
            uptime = int(float(fields[0]))
        except ValueError:
            pass
    running = sum(1 for p in procs_after.values() if p["state"] == "R")
    return {
        "cpu": round(cpu_percent(cpu_before.get("cpu"),
                                 cpu_after.get("cpu")), 1),
        "cores": cores,
        "mem": mem_block(mem, "MemTotal", "MemAvailable"),
        "swap": mem_block(mem, "SwapTotal", "SwapFree"),
        "load": load,
        "uptimeSec": uptime,
        "tasks": {"total": len(procs_after), "running": running},
        "processes": processes[:max(1, top)],
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--interval", type=float, default=0.25)
    parser.add_argument("--top", type=int, default=12)
    args = parser.parse_args(argv)
    interval = max(0.0, min(2.0, args.interval))
    print(json.dumps(collect(interval=interval, top=args.top),
                     ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
