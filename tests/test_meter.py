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


if __name__ == "__main__":
    unittest.main()
