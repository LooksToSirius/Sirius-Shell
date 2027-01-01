"""Sons da Sirius: tema proprio, perfis, teto e eventos.

Trava o contrato do plano: pico abaixo de -6 dBFS, silencioso sem
motor, essencial padrao, expressivo espacial/workspace/volume,
hover/rolagem/tecla nunca, rajada agrupada, 8 idiomas.
"""
import math
import os
import struct
import unittest
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(p):
    return (ROOT / p).read_text(encoding="utf-8")


class SoundThemeFiles(unittest.TestCase):
    def test_catalog_files_exist_and_peak_ceiling(self):
        sounds = ROOT / "assets" / "sounds"
        files = sorted(sounds.glob("*.wav"))
        self.assertGreaterEqual(len(files), 80)
        total = sum(f.stat().st_size for f in files)
        self.assertLess(total, 3 * 1024 * 1024, "tema acima de 3 MiB")
        ceiling = 10 ** (-6 / 20)
        for f in files:
            with wave.open(str(f)) as w:
                self.assertEqual(w.getsampwidth(), 2, f.name)
                dur = w.getnframes() / w.getframerate()
                raw = w.readframes(w.getnframes())
            self.assertLessEqual(dur, 1.8, f.name)
            vals = struct.unpack("<%dh" % (len(raw) // 2), raw)
            peak = max(abs(v) for v in vals) / 32767
            self.assertLessEqual(peak, ceiling + 0.001, f.name)
            self.assertGreater(peak, 0.1, f.name)

    def test_variants_spatial_workspace_volume_wallpaper(self):
        sounds = ROOT / "assets" / "sounds"
        for pos in ("left", "center", "right"):
            self.assertTrue((sounds / f"x-sirius-panel-open-{pos}.wav").exists())
            self.assertTrue((sounds / f"x-sirius-panel-close-{pos}.wav").exists())
        for ws in range(1, 11):
            for direction in ("left", "right"):
                self.assertTrue(
                    (sounds / f"x-sirius-workspace-{direction}-{ws}.wav").exists())
        for step in range(9):
            self.assertTrue((sounds / f"x-sirius-volume-{step}.wav").exists())
        for hue in range(6):
            self.assertTrue((sounds / f"x-sirius-wallpaper-{hue}.wav").exists())
        self.assertTrue((sounds / "index.theme").exists())
        self.assertTrue((sounds / "x-sirius-clipboard-denied.wav").exists())

    def test_generator_is_clean_synthesis(self):
        gen = read("scripts/generate-sounds.py")
        self.assertIn("PEAK = 10 ** (-6.2 / 20)", gen)
        self.assertNotIn("urllib", gen)
        self.assertNotIn("requests", gen)


class SoundService(unittest.TestCase):
    def test_defaults_essential_and_persisted(self):
        c = read("config/Config.qml")
        self.assertIn('property string soundProfile: "essencial"', c)
        self.assertIn("property int soundVolume: 60", c)
        self.assertIn('"soundProfile","soundVolume"', c)

    def test_silent_loads_no_engine(self):
        s = read("services/Sounds.qml")
        self.assertIn("active: root.enabled", s)
        self.assertIn('source: "SoundEngine.qml"', s)
        # QtMultimedia so no motor, nunca no servico sempre vivo
        self.assertNotIn("QtMultimedia", s)
        e = read("services/SoundEngine.qml")
        self.assertIn("import QtMultimedia", e)
        self.assertIn("SoundEffect", e)
        self.assertNotIn("pw-play", e)
        self.assertNotIn("execDetached", e)

    def test_ceiling_grouping_and_gates(self):
        s = read("services/Sounds.qml")
        self.assertIn("ceilingGain: 0.6", s)
        self.assertIn("Math.min(", s)
        self.assertIn("1500", s)          # rajada de notificacao
        self.assertIn('profile !== "expressivo"', s)
        self.assertIn("Config.dnd", s)
        self.assertIn("fullscreenActive", s)
        self.assertIn("SessionState.recording", s)
        e = read("services/SoundEngine.qml")
        self.assertIn("playing.length >= 4", e)  # polifonia limitada

    def test_no_hover_scroll_or_key_sounds(self):
        s = read("services/Sounds.qml")
        for banned in ("hover", "scroll", "key-press", "keypress"):
            self.assertNotIn(f'"{banned}"', s)

    def test_events_wired(self):
        self.assertIn('Sounds.play(urgency >= 2 ? "dialog-error"',
                      read("modules/notifications/Notifications.qml"))
        self.assertIn("Sounds.volumeNote(volume, sinkMuted)",
                      read("modules/osd/Osd.qml"))
        self.assertIn('Sounds.play("desktop-screen-lock")',
                      read("modules/lock/Lock.qml"))
        self.assertIn('Sounds.play("x-sirius-unlock")',
                      read("modules/lock/Lock.qml"))
        cap = read("modules/capture/Capture.qml")
        self.assertIn('Sounds.play("screen-capture")', cap)
        self.assertNotIn("camera-shutter", cap)
        self.assertIn("Sounds.panelSound(panel.open, tx,",
                      read("modules/bar/Bar.qml"))
        self.assertIn('Sounds.play("desktop-logout")',
                      read("modules/powermenu/PowerMenu.qml"))
        s = read("services/Sounds.qml")
        for ev in ("x-sirius-workspace", "battery-low",
                   "x-sirius-battery-critical", "power-plug",
                   "network-connectivity-lost", "x-sirius-wallpaper",
                   "x-sirius-clipboard-denied", "desktop-login"):
            self.assertIn(ev, s, ev)
        self.assertIn("clipboard-denied", read("scripts/clipboard.py"))

    def test_usb_connect_rises_disconnect_falls(self):
        s = read("services/Sounds.qml")
        self.assertIn('"device-added": ["device-added", "system", 0, 1]', s)
        self.assertIn(
            '"device-removed": ["device-removed", "system", 0, 1]', s)
        self.assertIn('"--subsystem-match=usb/usb_device"', s)
        # Monitor so com som ligado: silencioso custo zero.
        self.assertIn("running: root.enabled", s)
        gen = read("scripts/generate-sounds.py")
        self.assertIn('"device-added": (0.34, [\n'
                      '        dict(start=0.00, dur=0.22, semitones=0', gen)
        self.assertIn('"device-removed": (0.34, [\n'
                      '        dict(start=0.00, dur=0.22, semitones=7', gen)

    def test_settings_and_i18n(self):
        st = read("modules/settings/SettingsContent.qml")
        i = read("config/I18n.qml")
        for key in ("Sons", "Perfil de sons", "Silencioso", "Essencial",
                    "Expressivo", "Volume dos sons", "Ouvir",
                    "Tema sonoro", "Alertas", "Silenciar em tela cheia"):
            self.assertIn(f'I18n.tr("{key}")', st, key)
            self.assertEqual(i.count(f'"{key}":'), 7, key)


if __name__ == "__main__":
    unittest.main()
