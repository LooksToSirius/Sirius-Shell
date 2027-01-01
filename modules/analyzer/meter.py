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
sem reiniciar (integrated preservado, tambem na troca de sink);
"needs W C" diz se WAVE/CORR tem consumidor (estilo/modulos):
sem consumidor, o loop de amostras nem roda. Silencio digital
emite CORR/WAVE a ~4 Hz depois de 1 s (valores exatos, so o
ritmo cai); LUFS/TP do ebur128 nao sao afetados.

Robustez (auditoria 2026-12-29):
  - pw-record --raw + s16le: sem supor cabecalho AU de 24 bytes, que
    variava entre versoes do PipeWire e virava lixo numerico.
    Sem --raw (PipeWire < 1.4), cai pro formato antigo conhecido.
  - Troca de sink padrao e detectada (poll 1.5s) e so o pw-record
    reinicia no sink novo; o mesmo ffmpeg continua, entao o ebur128
    preserva Integrated/LRA com o gating R128 de verdade (somar
    segmentos pelo tempo de relogio contava o silencio que o gate
    exclui e errava o Integrated -- revisao Claude v3, 2026-12-29).
  - pw-record/ffmpeg mortos reiniciam (so a peca morta) com backoff
    e STATUS erro: nunca falha calado. Processo e desanexado
    (self.pw/self.ff = None) ANTES de matar, senao o laco principal
    acha que a captura morreu e inicia o pipeline segunda vez.
"""
import array
import math
from operator import mul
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
        self.lock = threading.RLock()
        self.stop = False
        self.reset_requested = False
        self.need_wave = True
        self.need_corr = True
        self.silent_frames = 0
        # CPU (auditoria P1): escrita no ffmpeg em lotes de ~100 ms
        # (o ebur128 emite a cada 100 ms; flush a cada chunk de
        # 16 ms so acordava o ffmpeg a toa) e gate de silencio
        # digital longo, ver feed_ffmpeg.
        self.ff_buf = []
        self.ff_buf_len = 0
        self.last_lufs = None
        self.silent_samples = 0
        self.ff_gated = False
        self.gated_emits = 0

    def emit(self, line):
        try:
            print(line, flush=True)
        except BrokenPipeError:
            self.stop = True
            self.stop_pipeline()
            raise SystemExit(0)

    def status(self, *parts):
        self.emit("STATUS " + " ".join(str(x) for x in parts))

    # ---- pecas do pipeline: captura (pw-record) e medidor (ffmpeg)
    # sao independentes. Troca de sink/reset/morte reinicia so a
    # peca afetada; o ffmpeg vivo preserva Integrated/LRA.
    @staticmethod
    def _terminate(proc):
        if proc is not None and proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=1)
            except subprocess.TimeoutExpired:
                proc.kill()

    def _detach_pw(self):
        """Desanexa antes de matar: o laco principal ve que o pw
        antigo nao e mais o atual e adota o novo, sem reiniciar
        o pipeline segunda vez."""
        with self.lock:
            old, self.pw = self.pw, None
        return old

    def _detach_ff(self):
        with self.lock:
            old, self.ff = self.ff, None
            self.generation += 1  # leitor antigo cala
        return old

    def _spawn_pw(self, sink):
        args = ["pw-record", "--target=" + sink,
                "-P", "{ stream.capture.sink=true }",
                "--format=s16", "--rate=48000", "--channels=2"]
        if self.raw:
            args.append("--raw")
        args.append("-")
        pw = subprocess.Popen(args, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL)
        if not self.raw:
            pw.stdout.read(24)  # cabecalho AU do formato antigo
        with self.lock:
            self.pw = pw
            self.sink = sink
        return pw

    def _spawn_ff(self):
        fmt = "s16le" if self.raw else "s16be"
        ff = subprocess.Popen(
            ["ffmpeg", "-hide_banner", "-threads", "1",
             "-f", fmt, "-ar", "48000",
             "-ac", "2", "-i", "-", "-af", "ebur128=peak=true",
             "-f", "null", "-"],
            stdin=subprocess.PIPE, stderr=subprocess.PIPE)
        with self.lock:
            self.ff = ff
            self.ff_buf = []
            self.ff_buf_len = 0
            self.silent_samples = 0
            self.ff_gated = False
            self.generation += 1
            gen = self.generation
        threading.Thread(target=self.read_ffmpeg, args=(ff, gen),
                         daemon=True).start()
        return ff

    def start_pipeline(self, sink):
        """Sobe captura + medidor (inicio ou recuperacao total)."""
        self._terminate(self._detach_pw())
        self._terminate(self._detach_ff())
        self._spawn_ff()
        self._spawn_pw(sink)
        self.status("ok", sink)

    def switch_sink(self, sink):
        """Troca de sink: so o pw-record reinicia. O mesmo ffmpeg
        segue recebendo PCM no mesmo formato, entao Integrated/LRA
        continuam sendo os do ebur128, sem acumulador por relogio."""
        with self.lock:
            if sink == self.sink and self.pw is not None:
                return False
            old = self._detach_pw()
        self._terminate(old)
        if self.ff is None or self.ff.poll() is not None:
            self._terminate(self._detach_ff())
            self._spawn_ff()
        self._spawn_pw(sink)
        self.status("ok", sink)
        return True

    def restart_capture(self, expected):
        """Captura morreu: reinicia so ela, se ainda for a atual.
        Se outro caminho ja trocou (sink), nao inicia segunda vez."""
        with self.lock:
            if self.pw is not expected:
                return False
            old = self._detach_pw()
            sink = self.sink
        self._terminate(old)
        self._spawn_pw(sink)
        self.status("ok", sink)
        return True

    def restart_ffmpeg(self, expected):
        """ffmpeg morreu ou reset pedido: reinicia so ele (Integrated
        zera, e o STATUS ja avisou). Captura continua."""
        with self.lock:
            if self.ff is not expected:
                return False
            old = self._detach_ff()
        self._terminate(old)
        self._spawn_ff()
        return True

    def stop_pipeline(self):
        old_pw = self._detach_pw()
        old_ff = self._detach_ff()
        self._terminate(old_pw)
        self._terminate(old_ff)

    def read_ffmpeg(self, ff, gen):
        try:
            for line in ff.stderr:
                if gen != self.generation:
                    return
                parsed = parse_ebur128(line)
                if parsed:
                    self.last_lufs = parsed
                    short, tp, mom, integ, lra = parsed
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
                try:
                    self.switch_sink(sink)
                except Exception as exc:
                    self.status("erro", "sink", exc)

    def watch_stdin(self):
        try:
            for line in sys.stdin:
                cmd = line.strip()
                if cmd == "reset":
                    # Zera Integrated/LRA reiniciando so o ffmpeg;
                    # a captura segue e o laco principal sobe o
                    # medidor novo no proximo chunk.
                    self.reset_requested = True
                    self.status("reiniciando", "reset")
                    self._terminate(self._detach_ff())
                elif cmd.startswith("fps "):
                    # FPS so muda o ritmo de CORR/WAVE: trocar sem
                    # reiniciar preserva o LUFS integrated.
                    try:
                        self.fps = max(10, min(120, int(cmd.split()[1])))
                        self.chunk = max(400, 48000 // self.fps)
                    except (ValueError, IndexError):
                        pass
                elif cmd.startswith("needs "):
                    # WAVE so p/ waveform/linha; CORR so p/ modulos
                    # correlacao/pico-lr/rms. Sem consumidor, nao
                    # calcular nem emitir (auditoria item 2).
                    try:
                        _n, w, c = cmd.split()
                        self.need_wave = w == "1"
                        self.need_corr = c == "1"
                    except ValueError:
                        pass
                elif cmd == "quit":
                    self.stop = True
                    self.stop_pipeline()
                    return
        except Exception:
            pass

    def emit_frame(self, data):
        need_wave = getattr(self, "need_wave", True)
        need_corr = getattr(self, "need_corr", True)
        if not need_wave and not need_corr:
            return
        # Silencio digital: any() em C, sem loop Python. Depois de
        # 1 s de piso, CORR/WAVE caem para ~4 Hz (o valor continua
        # exato; LUFS/TP vem do ebur128 e nao muda de ritmo).
        if not any(data):
            self.silent_frames = getattr(self, "silent_frames", 0) + 1
            step = max(1, self.fps // 4)
            if (self.silent_frames > self.fps
                    and self.silent_frames % step != 0):
                return
            if need_corr:
                self.emit("CORR 0.00 -60.0 -60.0 -60.0 x")
            if need_wave:
                self.emit("WAVE " + " ".join(["0.000"] * 144))
            return
        self.silent_frames = 0
        vals = array.array("h")
        vals.frombytes(data[:len(data) // 4 * 4])
        if sys.byteorder == "big" or not self.raw:
            vals.byteswap()
        n = len(vals) // 2
        if n == 0:
            return
        # Dominio inteiro (int16): somas exatas em int, conversao
        # para float so no fim. CORR sem loop Python por amostra:
        # fatias L/R e sum(map(mul)) rodam em C com o mesmo inteiro
        # exato do loop antigo. WAVE mantem o loop de buckets, que
        # so existe quando o estilo consome.
        sl = sr = slr = 0
        peakl = peakr = 0
        if need_corr:
            left = vals[0::2]
            right = vals[1::2]
            sl = sum(map(mul, left, left))
            sr = sum(map(mul, right, right))
            slr = sum(map(mul, left, right))
            peakl = max(max(left), -min(left))
            peakr = max(max(right), -min(right))
        buckets = []
        if need_wave:
            per = max(1, n // 48)
            sgn = bl = br = 0
            cnt = 0
            for i in range(0, 2 * n, 2):
                l = vals[i]
                r = vals[i + 1]
                al = l if l >= 0 else -l
                ar = r if r >= 0 else -r
                if al > bl:
                    bl = al
                if ar > br:
                    br = ar
                m = l + r
                if (m if m >= 0 else -m) > (sgn if sgn >= 0 else -sgn):
                    sgn = m
                cnt += 1
                if cnt >= per and len(buckets) < 144:
                    buckets += [f"{bl / 32768:.3f}", f"{br / 32768:.3f}",
                                f"{sgn / 65536:.3f}"]
                    bl = br = sgn = 0
                    cnt = 0
        if need_corr:
            corr = slr / math.sqrt(sl * sr) if sl > 0 and sr > 0 else 0
            db = lambda x: 20 * math.log10(x / 32768) if x > 0 else -60.0
            rms = math.sqrt((sl + sr) / (2 * n)) / 32768
            rms_db = 20 * math.log10(rms) if rms > 0 else -60.0
            self.emit(f"CORR {corr:.2f} {db(peakl):.1f} {db(peakr):.1f} "
                      f"{rms_db:.1f} x")
        if need_wave:
            self.emit("WAVE " + " ".join(buckets))

    def feed_ffmpeg(self, data):
        """Entrega PCM ao ebur128 com custo minimo, sem mudar a
        medicao. Lotes de ~100 ms. Silencio digital: os primeiros
        3,5 s sao alimentados (short-term decai ate o piso de
        verdade); depois disso o ffmpeg para de receber silencio,
        que o gate absoluto do R128 excluiria do Integrated de
        qualquer forma, e o piso e emitido a ~4 Hz com Integrated
        e LRA preservados da ultima leitura real. Primeiro chunk
        com som retoma a alimentacao na hora."""
        if not any(data):
            self.silent_samples += len(data) // 4
            if self.silent_samples > 48000 * 3.5:
                if not self.ff_gated:
                    self.ff_gated = True
                    self.ff_buf = []
                    self.ff_buf_len = 0
                    self.gated_emits = 0
                self.gated_emits += 1
                step = max(1, self.fps // 4)
                if self.gated_emits % step == 1:
                    integ = self.last_lufs[3] if self.last_lufs else FLOOR
                    lra = self.last_lufs[4] if self.last_lufs else 0.0
                    self.emit("LUFS %.1f %.1f %.1f %.1f %.1f"
                              % (FLOOR, FLOOR, FLOOR, integ, lra))
                return True
        else:
            self.silent_samples = 0
            self.ff_gated = False
        if not isinstance(self.ff_buf, list):
            self.ff_buf, self.ff_buf_len = [], 0
        self.ff_buf.append(data)
        self.ff_buf_len += len(data)
        if self.ff_buf_len < 48000 * 4 // 10:
            return True
        ff = self.ff
        if ff is None or ff.poll() is not None:
            return False
        chunks, self.ff_buf = self.ff_buf, []
        self.ff_buf_len = 0
        try:
            for chunk in chunks:
                ff.stdin.write(chunk)
            ff.stdin.flush()
        except (BrokenPipeError, OSError):
            return False
        return True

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
                self.start_pipeline(sink)
                backoff = 0.5
                while not self.stop:
                    pw = self.pw
                    if pw is None:
                        time.sleep(0.05)
                        continue  # troca de sink em andamento
                    data = pw.stdout.read(self.chunk * 4)
                    if not data:
                        if pw is not self.pw:
                            continue  # adota a captura do sink novo
                        self.status("reiniciando", "captura-morreu")
                        time.sleep(backoff)
                        backoff = min(5.0, backoff * 2)
                        self.restart_capture(pw)
                        continue
                    backoff = 0.5
                    ff = self.ff
                    if ff is None or ff.poll() is not None:
                        if not self.reset_requested:
                            self.status("reiniciando", "ffmpeg-morreu")
                        self.reset_requested = False
                        self.restart_ffmpeg(ff)
                        ff = self.ff
                        if ff is None:
                            continue
                    if not self.feed_ffmpeg(data):
                        # Reset/troca no meio da escrita: lote
                        # perdido, proxima volta resolve.
                        continue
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
