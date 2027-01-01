"""Testes do medidor (parse do ebur128).

Rodar: python3 -m unittest discover -s tests
O caso de silencio e o que pegou a regressao de 2026-12-29:
ffmpeg escreve nan em M/S e -inf em FTPK, e a linha inteira
era descartada, congelando a leitura.
"""
import importlib.util
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "meter", ROOT / "modules/analyzer/meter.py")
meter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(meter)


def line(m, s, i, lra, ftpkl, ftpkr):
    return (f"[Parsed_ebur128_0 @ 0x0] t: 3.0 TARGET:-23 LUFS "
            f"M: {m} S: {s} I: {i} LUFS LRA: {lra} LU "
            f"FTPK: {ftpkl} {ftpkr} dBFS TPK: -23.0 -23.0 dBFS").encode()


class ParseEbur128(unittest.TestCase):
    def test_tom_referencia(self):
        # seno -23 dBFS -> -23 LUFS, TP -23
        self.assertEqual(
            meter.parse_ebur128(line("-23.0", "-23.0", "-23.0", "0.0",
                                     "-23.0", "-23.0")),
            (-23.0, -23.0, -23.0, -23.0, 0.0))

    def test_silencio_nan_inf_nao_descarta(self):
        parsed = meter.parse_ebur128(
            line("nan", "nan", "-26.1", "0.0", "-inf", "-inf"))
        self.assertIsNotNone(parsed)
        short, tp, mom, integ, lra = parsed
        self.assertEqual((short, tp, mom), (-70.0, -70.0, -70.0))
        self.assertEqual(integ, -26.1)

    def test_silencio_total_piso(self):
        self.assertEqual(
            meter.parse_ebur128(line("-inf", "-inf", "-inf", "0.0",
                                     "-inf", "-inf")),
            (-70.0, -70.0, -70.0, -70.0, 0.0))

    def test_true_peak_e_o_maior_canal(self):
        parsed = meter.parse_ebur128(
            line("-10.0", "-11.0", "-12.0", "4.5", "-6.0", "-9.0"))
        self.assertEqual(parsed[1], -6.0)
        self.assertEqual(parsed[4], 4.5)

    def test_linha_lixo(self):
        self.assertIsNone(meter.parse_ebur128(b"qualquer coisa"))



import io
import threading


class FakeProc:
    def __init__(self, meter_obj=None):
        self.stdout = io.BytesIO(b"")
        self.stdin = io.BytesIO()
        self.stderr = []
        self.dead = False
        self.meter_obj = meter_obj
        self.pw_at_terminate = "nao-terminou"

    def poll(self):
        return 0 if self.dead else None

    def terminate(self):
        if self.meter_obj is not None:
            self.pw_at_terminate = self.meter_obj.pw
        self.dead = True

    def wait(self, timeout=None):
        return 0

    def kill(self):
        self.dead = True


class Pipeline(unittest.TestCase):
    """Troca de sink/reset/morte reinicia so a peca afetada.

    Regressoes da revisao v3: Integrated somado por relogio entre
    sinks (errado) e inicio duplo do pipeline na troca de sink.
    """

    def setUp(self):
        self.m = meter.Meter.__new__(meter.Meter)
        m = self.m
        m.fps, m.chunk, m.raw = 60, 800, True
        m.sink = "sink-a"
        m.pw, m.ff = FakeProc(m), FakeProc(m)
        m.generation = 1
        m.lock = threading.RLock()
        m.stop = False
        m.reset_requested = False
        m.emit = lambda line: None
        m.ff_buf = bytearray()
        m.last_lufs = None
        m.silent_samples = 0
        m.ff_gated = False
        m.gated_emits = 0
        self.spawned = []
        self.real_popen = meter.subprocess.Popen

        def fake_popen(args, **kw):
            proc = FakeProc(m)
            self.spawned.append((args, proc))
            return proc

        meter.subprocess.Popen = fake_popen

    def tearDown(self):
        meter.subprocess.Popen = self.real_popen

    def test_troca_de_sink_mantem_o_mesmo_ffmpeg(self):
        ff_before = self.m.ff
        self.assertTrue(self.m.switch_sink("sink-b"))
        # Integrated/LRA sao do ebur128: ffmpeg nao pode trocar
        self.assertIs(self.m.ff, ff_before)
        self.assertEqual(len(self.spawned), 1)
        self.assertEqual(self.spawned[0][0][0], "pw-record")
        self.assertIn("--target=sink-b", self.spawned[0][0])
        self.assertEqual(self.m.sink, "sink-b")

    def test_desanexa_antes_de_matar_sem_inicio_duplo(self):
        old_pw = self.m.pw
        self.m.switch_sink("sink-b")
        # ao terminar o pw antigo, ele ja nao era o atual: o laco
        # principal adota o novo em vez de reiniciar o pipeline
        self.assertIsNone(old_pw.pw_at_terminate)
        # restart tardio da captura antiga nao spawna de novo
        self.assertFalse(self.m.restart_capture(old_pw))
        self.assertEqual(len(self.spawned), 1)

    def test_captura_morta_reinicia_so_ela(self):
        ff_before = self.m.ff
        self.assertTrue(self.m.restart_capture(self.m.pw))
        self.assertIs(self.m.ff, ff_before)
        self.assertEqual(len(self.spawned), 1)
        self.assertEqual(self.spawned[0][0][0], "pw-record")

    def test_reset_ffmpeg_mantem_captura(self):
        pw_before = self.m.pw
        self.assertTrue(self.m.restart_ffmpeg(self.m.ff))
        self.assertIs(self.m.pw, pw_before)
        self.assertEqual(len(self.spawned), 1)
        self.assertEqual(self.spawned[0][0][0], "ffmpeg")

    def test_silencio_longo_para_de_alimentar_ffmpeg(self):
        # Auditoria P1 (CPU): depois de 3,5 s de silencio digital
        # o ebur128 nao recebe mais silencio, o piso e emitido com
        # Integrated/LRA preservados e som retoma na hora.
        out = []
        self.m.emit = out.append
        self.m.last_lufs = (-20.0, -1.0, -18.0, -14.5, 6.0)
        silence = b"\0" * (800 * 4)
        for _ in range(300):
            self.assertTrue(self.m.feed_ffmpeg(silence))
        self.assertTrue(self.m.ff_gated)
        self.assertTrue(out)
        self.assertIn("-14.5 6.0", out[0])
        written = len(self.m.ff.stdin.getvalue())
        for _ in range(120):
            self.m.feed_ffmpeg(silence)
        self.assertEqual(len(self.m.ff.stdin.getvalue()), written)
        sound = b"\x01\0\x01\0" * 800
        for _ in range(6):
            self.m.feed_ffmpeg(sound)
        self.assertFalse(self.m.ff_gated)
        self.assertGreater(len(self.m.ff.stdin.getvalue()), written)


if __name__ == "__main__":
    unittest.main()
