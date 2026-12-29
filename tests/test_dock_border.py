"""Docks sem bordas coloridas em todos os estilos: superficie e
tooltip com border.width 0, sem border.color, sem a luz de borda
(rim) do Prisma nem a opcao morta em Config/Settings/I18n."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class DockSemBorda(unittest.TestCase):
    def test_superficie_e_tooltip_sem_borda(self):
        dock = read("modules/dock/Dock.qml")
        widths = re.findall(r"border\.width:\s*([^\n]+)", dock)
        self.assertTrue(widths, "border.width explicito some")
        for w in widths:
            self.assertEqual(w.strip(), "0", w)
        self.assertNotIn("border.color", dock)

    def test_sem_rim_colorido(self):
        for rel in ("modules/dock/Dock.qml", "config/Config.qml",
                    "modules/settings/SettingsContent.qml",
                    "config/I18n.qml"):
            src = read(rel)
            self.assertNotIn('dockOpt("rim")', src, rel)
            self.assertNotIn("rim:true", src, rel)
            self.assertNotIn("Luz de borda do tema", src, rel)

    def test_estilos_continuam(self):
        config = read("config/Config.qml")
        for style in ("base", "pier", "prisma", "veu", "sintonia",
                      "vidro"):
            self.assertIn('"%s"' % style, config)


if __name__ == "__main__":
    unittest.main()
