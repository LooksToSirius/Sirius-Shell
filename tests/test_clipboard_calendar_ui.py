"""Clipboard e calendario desenhados: ligacao e decisoes de design."""
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


class ClipboardUI(unittest.TestCase):
    def test_no_cliphist_in_ui(self):
        for rel in ("modules/panel/Panel.qml", "modules/bar/Bar.qml"):
            self.assertNotIn("cliphist", read(rel), rel)

    def test_panel_uses_private_backend(self):
        panel = read("modules/panel/Panel.qml")
        self.assertIn("scripts/clipboard.py", panel)
        self.assertIn("ensure-watcher", panel)
        self.assertIn("Senhas e tokens ficam fora do histórico", panel)

    def test_clipboard_bind_default_combo(self):
        # Super+B e Super+V podem ja estar em uso no Hyprland do usuario;
        # SUPER+SHIFT+V como padrao do clipboard em 2027-01-01.
        self.assertIn('clipboard: "SUPER+SHIFT+V"', read("config/Config.qml"))
        self.assertIn('("clipboard", "Clipboard", "SUPER+SHIFT+V")',
                      read("scripts/keybinds.py"))
        self.assertIn('name: "clipboard"', read("modules/bar/Bar.qml"))


class CalendarUI(unittest.TestCase):
    def test_clock_opens_calendar(self):
        bar = read("modules/bar/Bar.qml")
        self.assertIn('case "menu-clock": openOnly("calendar")', bar)

    def test_fixed_42_cells_with_reminder_dots(self):
        panel = read("modules/panel/Panel.qml")
        self.assertIn("i < 42", panel)
        self.assertIn("hasReminder", panel)
        self.assertIn("inMonth", panel)

    def test_keyboard_navigation(self):
        panel = read("modules/panel/Panel.qml")
        for key in ("onLeftPressed", "onRightPressed", "onUpPressed",
                    "onDownPressed", "Key_PageUp", "Key_PageDown",
                    "Key_Home"):
            self.assertIn(key, panel)

    def test_no_invented_events(self):
        # Ponto no dia vem so de lembrete real do usuario.
        panel = read("modules/panel/Panel.qml")
        self.assertIn("for (const r of reminders) reminderDates[r.date]",
                      panel)


if __name__ == "__main__":
    unittest.main()
