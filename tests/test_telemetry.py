import importlib.util
import os
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "telemetry", os.path.join(ROOT, "scripts", "telemetry.py"))
telemetry = importlib.util.module_from_spec(spec)
spec.loader.exec_module(telemetry)


class Telemetry(unittest.TestCase):
    def test_pct_delta(self):
        self.assertIsNone(telemetry.pct_delta(None, (50, 100)))
        self.assertIsNone(telemetry.pct_delta((50, 100), (50, 100)))
        self.assertEqual(telemetry.pct_delta((50, 100), (75, 200)), 75.0)
        self.assertEqual(telemetry.pct_delta((0, 0), (0, 100)), 100.0)
        self.assertEqual(telemetry.pct_delta((0, 0), (100, 100)), 0.0)

    def test_disk_candidates(self):
        self.assertEqual(telemetry.disk_candidates("sda2"), ["sda2", "sda"])
        self.assertEqual(telemetry.disk_candidates("nvme0n1p3"),
                         ["nvme0n1p3", "nvme0n1"])
        self.assertEqual(telemetry.disk_candidates("mmcblk0p2"),
                         ["mmcblk0p2", "mmcblk0"])
        self.assertEqual(telemetry.disk_candidates(None), [])

    def test_snapshot_shape(self):
        data, state = telemetry.snapshot({}, 0)
        for key in ("cpu", "cores", "freq_mhz", "mem", "gpu", "cpu_temp", "net",
                    "disk", "temps", "load", "processes", "uptime",
                    "kernel"):
            self.assertIn(key, data)
        self.assertIsNone(data["cpu"])  # primeiro tick nao tem delta
        self.assertTrue(data["cores"])
        self.assertTrue(all(c is None for c in data["cores"]))
        if data["mem"]:
            self.assertGreater(data["mem"]["total"], 0)
            self.assertGreaterEqual(data["mem"]["pct"], 0)
            self.assertLessEqual(data["mem"]["pct"], 100)
        data2, _ = telemetry.snapshot(state, 1.0)
        if data2["cpu"] is not None:
            self.assertGreaterEqual(data2["cpu"], 0)
            self.assertLessEqual(data2["cpu"], 100)

    def _fake_gpu(self, root, busy=None, temp_milli=None):
        dev = os.path.join(root, "drm", "card0", "device")
        os.makedirs(dev)
        # Maquina do Rafael: sem gpu_busy_percent, VRAM/GTT reais.
        files = {"mem_info_vram_used": 840 * 1024 * 1024,
                 "mem_info_vram_total": 2 * 1024 ** 3,
                 "mem_info_gtt_used": 99 * 1024 * 1024,
                 "mem_info_gtt_total": 5 * 1024 ** 3}
        if busy is not None:
            files["gpu_busy_percent"] = busy
        for name, value in files.items():
            with open(os.path.join(dev, name), "w") as f:
                f.write(str(value) + "\n")
        if temp_milli is not None:
            hw = os.path.join(dev, "hwmon", "hwmon3")
            os.makedirs(hw)
            with open(os.path.join(hw, "temp1_input"), "w") as f:
                f.write(str(temp_milli) + "\n")
        # Conector nao e placa: card0-DP-1 nao pode virar GPU.
        os.makedirs(os.path.join(root, "drm", "card0-DP-1"))
        return os.path.join(root, "drm"), os.path.join(root, "hwmon")

    def test_gpu_sem_ocupacao_mostra_vram(self):
        with tempfile.TemporaryDirectory() as root:
            drm, hwmon = self._fake_gpu(root, temp_milli=61000)
            gpu = telemetry.read_gpu(drm, hwmon)
            self.assertIsNone(gpu["busy"])  # nao inventa ocupacao
            self.assertEqual(gpu["vram_used"], 840 * 1024 * 1024)
            self.assertEqual(gpu["vram_total"], 2 * 1024 ** 3)
            self.assertAlmostEqual(gpu["vram_pct"], 41.0, places=1)
            self.assertAlmostEqual(gpu["gtt_pct"], 1.9, places=1)
            self.assertEqual(gpu["temp_c"], 61.0)

    def test_gpu_com_ocupacao(self):
        with tempfile.TemporaryDirectory() as root:
            drm, hwmon = self._fake_gpu(root, busy=37)
            gpu = telemetry.read_gpu(drm, hwmon)
            self.assertEqual(gpu["busy"], 37)
            self.assertIsNone(gpu["temp_c"])

    def test_gpu_ausente_e_none(self):
        with tempfile.TemporaryDirectory() as root:
            self.assertIsNone(telemetry.read_gpu(
                os.path.join(root, "drm"), os.path.join(root, "hwmon")))

    def test_cpu_temp_so_do_chip_da_cpu(self):
        with tempfile.TemporaryDirectory() as root:
            for chip, milli in (("ps4_fan", 55000), ("k10temp", 62500)):
                d = os.path.join(root, chip)
                os.makedirs(d)
                with open(os.path.join(d, "name"), "w") as f:
                    f.write(chip + "\n")
                with open(os.path.join(d, "temp1_input"), "w") as f:
                    f.write(str(milli) + "\n")
            self.assertEqual(telemetry.read_cpu_temp(root), 62.5)


class TelemetryUi(unittest.TestCase):
    """Coleta a 1 Hz, desenho a 60 fps sem custo por quadro."""

    def _read(self, *parts):
        with open(os.path.join(ROOT, *parts)) as f:
            return f.read()

    def test_barras_interpolam_linear_sem_overshoot(self):
        for src in (self._read("components", "MeterRow.qml"),
                    self._read("modules", "panel", "Panel.qml")):
            self.assertIn("Behavior on scale", src)
            self.assertIn("Easing.Linear", src)
            self.assertIn("980", src)
        # Coleta continua 1 Hz: nenhum timer de quadro novo.
        panel = self._read("modules", "panel", "Panel.qml")
        self.assertIn('scripts/telemetry.py", "stream"', panel)

    def test_sparkline_roda_por_transform_sem_repaint(self):
        src = self._read("components", "Sparkline.qml")
        self.assertIn("Translate", src)
        self.assertIn("shiftAnim", src)
        self.assertNotIn("Timer", src)
        # 61 pontos p/ rolagem, no buffer continuo do BarStats.
        stats = self._read("services", "BarStats.qml")
        self.assertIn("slice(-60)", stats)

    def test_historico_continuo_fora_do_painel(self):
        # Grafico abre ja cheio: coleta leve sempre ligada no
        # BarStats, painel so le; fechar nao zera o passado e a
        # telemetria pesada continua so com a aba aberta.
        stats = self._read("services", "BarStats.qml")
        self.assertIn("property var cpuHist", stats)
        self.assertIn("property var ramHist", stats)
        self.assertIn("scripts/bar-stats.py", stats)
        panel = self._read("modules", "panel", "Panel.qml")
        self.assertIn("values: BarStats.cpuHist", panel)
        self.assertIn("values: BarStats.ramHist", panel)
        self.assertNotIn("root.cpuHist = []", panel)
        self.assertNotIn("property var cpuHist", panel)

    def test_nucleos_modelo_fixo_nao_recria_delegates(self):
        panel = self._read("modules", "panel", "Panel.qml")
        self.assertIn("root.tele.cores.length : 0", panel)


if __name__ == "__main__":
    unittest.main()
