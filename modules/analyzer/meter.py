import subprocess, sys, math, struct, os, re, threading
FPS = max(10, min(120, int(sys.argv[1]))) if len(sys.argv) > 1 else 60
CHUNK = max(400, 48000 // FPS)
sink = subprocess.check_output(["pactl","get-default-sink"], text=True).strip()
pw = subprocess.Popen(["pw-record","--target="+sink,"-P","{ stream.capture.sink=true }","--format=s16","--rate=48000","--channels=2","-"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
ff = subprocess.Popen(["ffmpeg","-hide_banner","-f","s16be","-ar","48000","-ac","2","-i","-","-af","ebur128=peak=true","-f","null","-"], stdin=subprocess.PIPE, stderr=subprocess.PIPE)
def read_ff():
    for line in ff.stderr:
        m = re.search(rb"S:\s*([0-9.-]+).*FTPK:\s*([0-9.-]+)\s+([0-9.-]+)", line)
        if m:
            print(f"LUFS {float(m.group(1)):.1f} {max(float(m.group(2)),float(m.group(3))):.1f}", flush=True)
threading.Thread(target=read_ff, daemon=True).start()
pw.stdout.read(24)
while True:
    data = pw.stdout.read(CHUNK*4)
    if not data: break
    ff.stdin.write(data); ff.stdin.flush()
    n = len(data)//4
    vals = struct.unpack(">"+ "hh"*n, data[:n*4])
    sl = sr = slr = 0.0; peakl = peakr = 0.0
    buckets = []
    per = max(1, n // 48)
    sgn = 0.0
    bl = br = 0.0; cnt = 0
    for i in range(n):
        l, r = vals[2*i]/32768, vals[2*i+1]/32768
        sl += l*l; sr += r*r; slr += l*r
        peakl = max(peakl, abs(l)); peakr = max(peakr, abs(r))
        bl = max(bl, abs(l)); br = max(br, abs(r)); cnt += 1
        m = (l + r) / 2
        if abs(m) > abs(sgn): sgn = m
        if cnt >= per and len(buckets) < 96:
            buckets += [f"{bl:.3f}", f"{br:.3f}", f"{sgn:.3f}"]; bl = br = 0.0; sgn = 0.0; cnt = 0
    corr = slr/math.sqrt(sl*sr) if sl > 0 and sr > 0 else 0
    db = lambda x: 20*math.log10(x) if x > 0 else -60.0
    rms = math.sqrt((sl + sr) / (2*n)) if n else 0
    print(f"CORR {corr:.2f} {db(peakl):.1f} {db(peakr):.1f} {db(rms):.1f} x", flush=True)
    print("WAVE " + " ".join(buckets), flush=True)
