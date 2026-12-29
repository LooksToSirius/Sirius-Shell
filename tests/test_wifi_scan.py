import importlib.util
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "wifi_scan", os.path.join(ROOT, "scripts", "wifi-scan.py"))
wifi = importlib.util.module_from_spec(spec)
spec.loader.exec_module(wifi)


class WifiScan(unittest.TestCase):
    def test_band(self):
        self.assertEqual(wifi.band_of("2437"), "2.4 GHz")
        self.assertEqual(wifi.band_of("5180"), "5 GHz")
        self.assertEqual(wifi.band_of(""), "")

    def test_parse_dedupe_sort(self):
        text = "\n".join([
            ":Vizinho:40:WPA2:2437:AA\\:BB\\:CC\\:00\\:00\\:01",
            "*:Garibaldi 5.8ghz:78:WPA2:5745:AA\\:BB\\:CC\\:00\\:00\\:02",
            ":Vizinho:65:WPA2:5180:AA\\:BB\\:CC\\:00\\:00\\:03",
            ":Fraca:20::2412:AA\\:BB\\:CC\\:00\\:00\\:04",
        ])
        nets = wifi.parse_list(text)
        self.assertEqual([n["ssid"] for n in nets],
                         ["Garibaldi 5.8ghz", "Vizinho", "Fraca"])
        self.assertTrue(nets[0]["connected"])
        self.assertEqual(nets[1]["signal"], 65)
        self.assertEqual(nets[1]["band"], "5 GHz")
        self.assertEqual(nets[2]["security"], "")

    def test_hidden_and_escaped_ssid(self):
        text = "\n".join([
            ":Rede\\:Casa:55:WPA3:5180:AA\\:BB\\:CC\\:00\\:00\\:05",
            ": :30:WPA2:2437:AA\\:BB\\:CC\\:00\\:00\\:06",
            "::30:WPA2:2437:AA\\:BB\\:CC\\:00\\:00\\:06",
        ])
        nets = wifi.parse_list(text)
        self.assertEqual(nets[0]["ssid"], "Rede:Casa")
        hidden = [n for n in nets if n["hidden"]]
        self.assertEqual(len(hidden), 1)
        self.assertEqual(hidden[0]["ssid"], "")


if __name__ == "__main__":
    unittest.main()
