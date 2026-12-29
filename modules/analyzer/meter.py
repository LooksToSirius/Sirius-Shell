#!/usr/bin/env python3
"""Medidor da Sirius: LUFS/true peak reais (ffmpeg ebur128, EBU R128)
+ correlacao/pico/RMS/waveform do audio do sink padrao.

Protocolo stdout (uma linha por evento):
  LUFS <short-term> <true-peak> <momentary> <integrated> <LRA>
  CORR <corr> <peakL dB> <peakR dB> <rms dB> x
  WAVE <48 buckets L R sinalizado...>
  STATUS ok <sink> | STATUS erro <motivo> | STATUS reiniciando <motivo>
Silencio digital vira piso -70 (gate absoluto do R128), nunca congela.
Comandos stdin: "reset" zera o integrated; "fps N" troca o ritmo
sem reiniciar (integrated preservado, tambem na troca de sink).

Robustez (auditoria 2026-12-29):
  - pw-record --raw + s16le: sem supor cabecalho AU de 24 bytes, que
    variava entre versoes do PipeWire e virava lixo numerico.
    Sem --raw (PipeWire < 1.4), cai pro formato antigo conhecido.
  - Troca de sink padrao e detectada (poll 1.5s) e a captura reinicia
    no sink novo, em vez de medir o antigo pra sempre.
  - pw-record/ffmpeg mortos reiniciam com backoff e STATUS erro:
    nunca falha calado.
"""
import array
import math
import re
import subprocess
import sys
import threading
import time

FLOOR = -70.0
# ffmpeg escreve nan em M/S e -inf em FTPK no silencio digital:
# sem aceitar os dois, a linha inteira e descartada e a leitura
# congela no ultimo valor (revisao Claude, 2026-12-29).
NUM = r"(-?inf|-?nan|-?[0-9]+(?:\.[0-9]+)?)"
EBUR = re.compile(
    rb"M:\s*" + NUM.encode() + rb".*?S:\s*" + NUM.encode()
    + rb".*?I:\s*" + NUM.encode() + rb".*?LRA:\s*" + NUM.encode()
    + rb".*?FTPK:\s*" + NUM.encode() + rb"\s+" + NUM.encode())


def _num(raw):
    v = float(raw)
    return FLOOR if math.isinf(v) or math.isnan(v) else max(FLOOR, v)


def parse_ebur128(line):
    """Linha do ebur128 -> (S, TP, M, I, LRA) ou None."""
    m = EBUR.search(line)
    if not m:
        return None
    mom, short, integ, lra, ftpkl, ftpkr = (_num(g) for g in m.groups())
    return short, max(ftpkl, ftpkr), mom, integ, max(0.0, lra)


def default_sink():
    try:
        return subprocess.check_output(
            ["pactl", "get-default-sink"], text=True,
            timeout=3).strip()
    except Exception:
        return ""


def has_raw():
    try:
        out = subprocess.run(["pw-record", "--help"], capture_output=True,
                             text=True, timeout=3)
        return "--raw" in (out.stdout + out.stderr)
    except Exception:
        return False


class Meter:
    def __init__(self, fps):
        self.fps = fps
        self.chunk = max(400, 48000 // fps)
        self.raw = has_raw()
        self.sink = ""
        self.pw = None
        self.ff = None
        self.generation = 0
        self.lock = threading.Lock()
        self.stop = False
        self.reset_requested = False
        # Integrated atravessa troca de sink: energia acumulada dos
        # segmentos anteriores (z*tempo), combinada com o segmento
        # atual. Aproximacao honesta: o gating R128 nao e reavaliado
        # entre segmentos, mas nao zera sem avisar. LRA e do segmento.
        self.prev_energy = 0.0
        self.prev_time = 0.0
        self.seg_start = 0.0
        self.seg_integrated = FLOOR

    def emit(self, line):
        try:
            print(line, flush=True)
        except BrokenPipeError:
            self.stop = True
            self.stop_pipeline()
            raise SystemExit(0)

    def status(self, *parts):
        self.emit("STATUS " + " ".join(str(x) for x in parts))

    def _finalize_segment(self):
        if self.seg_start and self.seg_integrated > FLOOR:
            dur = max(0.0, time.time() - self.seg_start)
            self.prev_energy += 10 ** ((self.seg_integrated + 0.691) / 10) * dur
            self.prev_time += dur
        self.seg_start = 0.0
        self.seg_integrated = FLOOR

    def start_pipeline(self, sink):
        self._finalize_segment()
        self.stop_pipeline()
        self.sink = sink
        args = ["pw-record", "--target=" + sink,
                "-P", "{ stream.capture.sink=true }",
                "--format=s16", "--rate=48000", "--channels=2"]
        if self.raw:
            args.append("--raw")
        args.append("-")
        self.pw = subprocess.Popen(args, stdout=subprocess.PIPE,
                                   stderr=subprocess.DEVNULL)
        fmt = "s16le" if self.raw else "s16be"
        self.ff = subprocess.Popen(
            ["ffmpeg", "-hide_banner", "-f", fmt, "-ar", "48000",
             "-ac", "2", "-i", "-", "-af", "ebur128=peak=true",
             "-f", "null", "-"],
            stdin=subprocess.PIPE, stderr=subprocess.PIPE)
        self.generation += 1
        gen = self.generation
        self.seg_start = time.time()
        threading.Thread(target=self.read_ffmpeg, args=(self.ff, gen),
                         daemon=True).start()
        if not self.raw:
            self.pw.stdout.read(24)  # cabecalho AU do formato antigo
        self.status("ok", sink)

    def stop_pipeline(self):
        for proc in (self.pw, self.ff):
            if proc is not None and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=1)
                except subprocess.TimeoutExpired:
                    proc.kill()
        self.pw = self.ff = None

    def read_ffmpeg(self, ff, gen):
        try:
            for line in ff.stderr:
                if gen != self.generation:
                    return
                parsed = parse_ebur128(line)
                if parsed:
                    short, tp, mom, integ, lra = parsed
                    self.seg_integrated = integ
                    if self.prev_time > 0:
                        dur = max(0.0, time.time() - self.seg_start)
                        energy = self.prev_energy
                        total = self.prev_time
                        if integ > FLOOR:
                            energy += 10 ** ((integ + 0.691) / 10) * dur
                            total += dur
                        if total > 0 and energy > 0:
                            integ = max(FLOOR,
                                        -0.691 + 10 * math.log10(energy / total))
                    self.emit("LUFS %.1f %.1f %.1f %.1f %.1f"
                              % (short, tp, mom, integ, lra))
        except Exception:
            pass

    def watch_sink(self):
        while not self.stop:
            time.sleep(1.5)
            sink = default_sink()
            if sink and self.sink and sink != self.sink:
                self.status("reiniciando", "sink-trocou")
                with self.lock:
                    try:
                        self.start_pipeline(sink)
                    except Exception as exc:
                        self.status("erro", "sink", exc)

    def watch_stdin(self):
        try:
            for line in sys.stdin:
                cmd = line.strip()
                if cmd == "reset":
                    self.prev_energy = 0.0
                    self.prev_time = 0.0
                    self.seg_integrated = FLOOR
                    self.seg_start = 0.0
                    self.reset_requested = True
                    if self.pw is not None and self.pw.poll() is None:
                        self.pw.terminate()  # forca reinicio do pipeline
                elif cmd.startswith("fps "):
                    # FPS so muda o ritmo de CORR/WAVE: trocar sem
                    # reiniciar preserva o LUFS integrated.
                    try:
                        self.fps = max(10, min(120, int(cmd.split()[1])))
                        self.chunk = max(400, 48000 // self.fps)
                    except (ValueError, IndexError):
                        pass
                elif cmd == "quit":
                    self.stop = True
                    self.stop_pipeline()
                    return
        except Exception:
            pass

    def emit_frame(self, data):
        vals = array.array("h")
        vals.frombytes(data[:len(data) // 4 * 4])
        if sys.byteorder == "big" or not self.raw:
            vals.byteswap()
        n = len(vals) // 2
        if n == 0:
            return
        sl = sr = slr = 0.0
        peakl = peakr = 0.0
        buckets = []
        per = max(1, n // 48)
        sgn = bl = br = 0.0
        cnt = 0
        for i in range(n):
            l, r = vals[2 * i] / 32768, vals[2 * i + 1] / 32768
            sl += l * l
            sr += r * r
            slr += l * r
            peakl = max(peakl, abs(l))
            peakr = max(peakr, abs(r))
            bl = max(bl, abs(l))
            br = max(br, abs(r))
            cnt += 1
            m = (l + r) / 2
            if abs(m) > abs(sgn):
                sgn = m
            if cnt >= per and len(buckets) < 96:
                buckets += [f"{bl:.3f}", f"{br:.3f}", f"{sgn:.3f}"]
                bl = br = sgn = 0.0
                cnt = 0
        corr = slr / math.sqrt(sl * sr) if sl > 0 and sr > 0 else 0
        db = lambda x: 20 * math.log10(x) if x > 0 else -60.0
        rms = math.sqrt((sl + sr) / (2 * n))
        self.emit(f"CORR {corr:.2f} {db(peakl):.1f} {db(peakr):.1f} "
                  f"{db(rms):.1f} x")
        self.emit("WAVE " + " ".join(buckets))

    def run(self):
        threading.Thread(target=self.watch_sink, daemon=True).start()
        threading.Thread(target=self.watch_stdin, daemon=True).start()
        backoff = 0.5
        while not self.stop:
            sink = default_sink()
            if not sink:
                self.status("erro", "sem-sink-padrao")
                time.sleep(backoff)
                backoff = min(5.0, backoff * 2)
                continue
            try:
                with self.lock:
                    self.start_pipeline(sink)
                backoff = 0.5
                while not self.stop:
                    pw, ff = self.pw, self.ff
                    if pw is None or ff is None:
                        time.sleep(0.05)
                        continue  # troca de sink em andamento
                    if ff.poll() is not None:
                        if ff is not self.ff:
                            continue  # pipeline novo ja subiu (sink)
                        self.status("reiniciando", "ffmpeg-morreu")
                        break
                    data = pw.stdout.read(self.chunk * 4)
                    if not data:
                        if pw is not self.pw:
                            continue  # adota o pipeline do sink novo
                        if self.reset_requested:
                            self.reset_requested = False
                            self.status("reiniciando", "reset")
                        else:
                            self.status("reiniciando", "captura-morreu")
                        break
                    try:
                        ff.stdin.write(data)
                        ff.stdin.flush()
                    except (BrokenPipeError, OSError):
                        if ff is not self.ff:
                            continue
                        self.status("reiniciando", "ffmpeg-morreu")
                        break
                    self.emit_frame(data)
            except Exception as exc:
                self.status("erro", exc)
            if not self.stop:
                time.sleep(backoff)
                backoff = min(5.0, backoff * 2)


def main():
    fps = max(10, min(120, int(sys.argv[1]))) if len(sys.argv) > 1 else 60
    Meter(fps).run()


if __name__ == "__main__":
    main()
