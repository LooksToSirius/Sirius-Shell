#!/usr/bin/env python3
"""Fontes embutidas: arquivos, licencas, FontLoader, doctor, install."""
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "assets", "fonts")
EXPECTED = {
    "Lexend.ttf": "Lexend-OFL.txt",
    "JetBrainsMonoNerdFont-Regular.ttf": "JetBrainsMono-OFL.txt",
    "JetBrainsMonoNerdFont-Bold.ttf": "JetBrainsMono-OFL.txt",
    "MaterialSymbolsOutlined-Regular.ttf":
        "MaterialSymbols-Apache-2.0.txt",
}


class EmbeddedFonts(unittest.TestCase):
    def test_font_files_are_real_ttf(self):
        for name in EXPECTED:
            path = os.path.join(FONTS, name)
            self.assertTrue(os.path.isfile(path), name)
            self.assertGreater(os.path.getsize(path), 10000, name)
            with open(path, "rb") as f:
                magic = f.read(4)
            self.assertIn(magic, (b"\x00\x01\x00\x00", b"OTTO",
                                  b"true"), name)

    def test_licenses_travel_with_fonts(self):
        for license_name in set(EXPECTED.values()):
            path = os.path.join(FONTS, license_name)
            self.assertTrue(os.path.isfile(path), license_name)
            text = open(path, encoding="utf-8").read()
            self.assertTrue("Open Font License" in text
                            or "Apache License" in text, license_name)
        readme = open(os.path.join(FONTS, "README.md"),
                      encoding="utf-8").read()
        # Aviso de modificacao da Material Symbols (Apache-2.0, 4b).
        self.assertIn("modificado", readme)

    def test_shell_loads_every_embedded_font(self):
        shell = open(os.path.join(ROOT, "shell.qml"),
                     encoding="utf-8").read()
        for name in EXPECTED:
            self.assertIn(f'FontLoader {{ source: Qt.resolvedUrl('
                          f'"assets/fonts/{name}") }}', shell)

    def test_doctor_and_installer_know_embedded_fonts(self):
        doctor = open(os.path.join(ROOT, "scripts", "doctor.py"),
                      encoding="utf-8").read()
        self.assertIn("EMBEDDED_FONTS", doctor)
        for name in EXPECTED:
            if "Bold" not in name:
                self.assertIn(name, doctor)
        install = open(os.path.join(ROOT, "install.sh"),
                       encoding="utf-8").read()
        for name in EXPECTED:
            self.assertIn(name, install)


if __name__ == "__main__":
    unittest.main()
