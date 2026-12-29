import importlib.util
import os
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "menus", os.path.join(ROOT, "scripts", "menus.py"))
menus = importlib.util.module_from_spec(spec)
spec.loader.exec_module(menus)


class Menus(unittest.TestCase):
    def test_audio_devices_marks_default_and_drops_monitors(self):
        out = menus.parse_pactl_devices(
            [{"name": "sink.a", "description": "Fone", "state": "RUNNING"},
             {"name": "sink.b", "description": "TV", "state": "IDLE"}],
            [{"name": "mic.a", "description": "Mic"},
             {"name": "sink.a.monitor", "description": "Monitor"}],
            {"default_sink_name": "sink.a",
             "default_source_name": "mic.a"})
        self.assertTrue(out["sinks"][0]["default"])
        self.assertFalse(out["sinks"][1]["default"])
        self.assertEqual([s["name"] for s in out["sources"]], ["mic.a"])

    def test_bt_info_battery_and_flags(self):
        info = menus.parse_bt_info(
            "Device AA:BB (public)\n\tAlias: KD-777\n\tPaired: yes\n"
            "\tTrusted: yes\n\tConnected: yes\n"
            "\tBattery Percentage: 0x50 (80)\n")
        self.assertEqual(info["battery"], 80)
        self.assertTrue(info["connected"] and info["trusted"])
        self.assertIsNone(menus.parse_bt_info("")["battery"])

    def test_weather_parse(self):
        out = menus.parse_weather({
            "current_condition": [{"temp_C": "31", "FeelsLikeC": "34",
                                   "humidity": "60",
                                   "windspeedKmph": "12",
                                   "weatherDesc": [{"value": "Sunny"}]}],
            "weather": [{"date": "2026-12-29", "mintempC": "24",
                         "maxtempC": "33",
                         "hourly": [{"time": "900", "tempC": "28",
                                     "chanceofrain": "10",
                                     "weatherDesc": [{"value": "Sunny"}]}]}],
        })
        self.assertEqual(out["temp"], "31")
        self.assertEqual(out["days"][0]["hours"][0]["time"], "09:00")
        self.assertEqual(out["days"][0]["max"], "33")

    def test_upower_parse(self):
        out = menus.parse_upower(
            "Device: /org/freedesktop/UPower/devices/headset\n"
            "  model: KD-777\n  percentage: 80%\n  state: discharging\n"
            "  time to empty: 5.2 hours\n  energy-rate: 0.4 W\n"
            "Device: /org/freedesktop/UPower/devices/DisplayDevice\n"
            "  percentage: 80%\n")
        self.assertEqual(len(out["devices"]), 2)
        self.assertEqual(out["devices"][0]["time_to_empty"], "5.2 hours")
        self.assertIsNone(out["devices"][1]["energy_rate"])

    def test_privacy_parse(self):
        out = menus.parse_pw_dump([
            {"type": "PipeWire:Interface:Node",
             "info": {"props": {"media.class": "Stream/Input/Audio",
                                "application.name": "Discord"}}},
            {"type": "PipeWire:Interface:Node",
             "info": {"props": {"media.class": "Stream/Input/Video",
                                "application.name": "Firefox"}}},
            {"type": "PipeWire:Interface:Node",
             "info": {"props": {"media.class": "Audio/Sink",
                                "node.name": "sink"}}},
        ])
        self.assertEqual(out["mic_apps"], ["Discord"])
        self.assertEqual(out["camera_apps"], ["Firefox"])
        self.assertEqual(out["screen_apps"], [])

    def test_reminders_and_pins_roundtrip(self):
        with tempfile.TemporaryDirectory() as d:
            os.environ["SIRIUS_STATE_DIR"] = d
            try:
                out = menus.reminders("add", ["2026-12-30", "pagar luz"])
                rid = out["reminders"][0]["id"]
                self.assertEqual(out["reminders"][0]["text"], "pagar luz")
                out = menus.reminders("delete", [rid])
                self.assertEqual(out["reminders"], [])
                out = menus.clipboard_pins("toggle", ["texto fixo"])
                self.assertEqual(out["pins"], ["texto fixo"])
                out = menus.clipboard_pins("toggle", ["texto fixo"])
                self.assertEqual(out["pins"], [])
            finally:
                del os.environ["SIRIUS_STATE_DIR"]


if __name__ == "__main__":
    unittest.main()
