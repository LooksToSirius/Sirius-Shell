"""Bateria: fantasma nunca aparece, notebook manda, aparelho entra."""
import importlib.util
import os
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load(name):
    spec = importlib.util.spec_from_file_location(
        name, os.path.join(ROOT, "scripts", name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


battery = load("battery")

GHOST = """Device: /org/freedesktop/UPower/devices/DisplayDevice
  power supply:         no
  updated:              Fri Jan  1 10:18:05 2027 (8141 seconds ago)
  has history:          no
  unknown
    warning-level:       none
    percentage:          0%
    icon-name:          'battery-missing-symbolic'
Daemon:
  on-battery:      no
"""

LAPTOP_AND_HEADSET = """Device: /org/freedesktop/UPower/devices/battery_BAT0
  native-path:          BAT0
  vendor:               LG
  model:                LGC123
  power supply:         yes
  battery
    present:             yes
    state:               discharging
    warning-level:       low
    energy-rate:         12.3 W
    percentage:          18%
    capacity:            91.2%
    technology:          lithium-ion
Device: /org/freedesktop/UPower/devices/headset_dev_AA_BB_CC_DD_EE_FF
  native-path:          /org/bluez/hci0/dev_AA_BB_CC_DD_EE_FF
  model:                KD-777
  power supply:         no
  headset
    present:             yes
    state:               discharging
    percentage:          80%
"""


class Battery(unittest.TestCase):
    def test_desktop_ghost_never_appears(self):
        self.assertEqual(battery.parse_upower(GHOST), [])

    def test_laptop_is_main_device_is_not(self):
        devs = battery.parse_upower(LAPTOP_AND_HEADSET)
        self.assertEqual(len(devs), 2)
        main = [d for d in devs if d["main"]]
        self.assertEqual(len(main), 1)
        self.assertEqual(main[0]["kind"], "laptop")
        self.assertEqual(main[0]["pct"], 18)
        headset = [d for d in devs if not d["main"]][0]
        self.assertEqual(headset["kind"], "headset")
        self.assertEqual(headset["pct"], 80)

    def test_real_zero_percent_laptop_still_shows(self):
        text = LAPTOP_AND_HEADSET.replace("percentage:          18%",
                                          "percentage:          0%")
        devs = battery.parse_upower(text)
        self.assertEqual(devs[0]["pct"], 0)
        self.assertTrue(devs[0]["main"])

    def test_absent_battery_slot_is_skipped(self):
        text = LAPTOP_AND_HEADSET.replace("present:             yes",
                                          "present:             no", 1)
        devs = battery.parse_upower(text)
        self.assertEqual([d["kind"] for d in devs], ["headset"])

    def test_sysfs_device_scope_is_peripheral(self):
        with tempfile.TemporaryDirectory() as root:
            dev = os.path.join(root, "hidpp_battery_0")
            os.makedirs(dev)
            for field, value in {
                    "type": "Battery", "present": "1", "capacity": "55",
                    "status": "Discharging", "scope": "Device",
                    "model_name": "MX Master 3",
                    "manufacturer": "Logitech"}.items():
                with open(os.path.join(dev, field), "w") as f:
                    f.write(value)
            out = battery.sysfs_devices(root)
        self.assertEqual(len(out), 1)
        self.assertEqual(out[0]["kind"], "mouse")
        self.assertFalse(out[0]["main"])
        self.assertEqual(out[0]["pct"], 55)

    def test_merge_dedupes_bluetooth_twin_and_sorts_main_first(self):
        up = battery.parse_upower(LAPTOP_AND_HEADSET)
        bt = [battery._device(
            id="bluetooth:AA:BB:CC:DD:EE:FF", name="KD-777",
            kind="headset", source="bluetooth", pct=79,
            native="AA:BB:CC:DD:EE:FF")]
        phone = [battery._device(
            id="kdeconnect:abc", name="moto g54 5G", kind="phone",
            source="kdeconnect", pct=66, native="abc")]
        out = battery.merge([up, bt, phone])
        self.assertEqual(len(out), 3)
        self.assertTrue(out[0]["main"])
        self.assertEqual([d["kind"] for d in out],
                         ["laptop", "phone", "headset"])

    def test_bt_info_parse(self):
        info = battery.parse_bt_info(
            "\tAlias: Pro Controller\n\tConnected: yes\n"
            "\tIcon: input-gaming\n\tBattery Percentage: 0x50 (80)\n")
        self.assertTrue(info["connected"])
        self.assertEqual(info["battery"], 80)
        self.assertEqual(battery.kind_from(info["icon"]), "gamepad")

    def test_bar_hides_without_real_battery(self):
        with open(os.path.join(ROOT, "modules/bar/Bar.qml"),
                  encoding="utf-8") as f:
            bar = f.read()
        with open(os.path.join(ROOT, "services/BarStats.qml"),
                  encoding="utf-8") as f:
            stats = f.read()
        self.assertIn("batteryHasAny", bar)
        self.assertIn("batteryBarChoice", stats)
        self.assertNotIn("upower -d", stats)


if __name__ == "__main__":
    unittest.main()
