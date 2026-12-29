"""Teclados: jp/cn fora da lista de layouts, IME fcitx5 honesto.

Regra: sem diferenca e sem IME arranca. cn sem IME = us, jp sem IME =
so pontuacao (sem kana); os dois vivem na secao Metodo de entrada
(scripts/ime.py), nao como layout puro. Allowlist do system.py tem
que cobrir tudo que a UI oferece (faltava o it) e manter jp/cn como
legado pra quem ja tinha escolhido.
"""
import importlib.util
import json
import os
import re
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent


def load(name, rel):
    spec = importlib.util.spec_from_file_location(name, ROOT / rel)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


ime = load("ime", "scripts/ime.py")
system = load("sirius_system_ime", "scripts/system.py")

EXPECTED_LAYOUTS = ["sistema", "br:abnt2", "br:", "us:", "us:intl",
                    "gb:", "es:", "latam:", "fr:", "de:", "it:", "pt:"]


def ui_layout_ids(rel):
    text = (ROOT / rel).read_text(encoding="utf-8")
    block = text[text.index("keyboardLayouts: ["):]
    block = block[:block.index("]")]
    return re.findall(r'\{id:"([^"]+)"', block)


class LayoutList(unittest.TestCase):
    def test_settings_and_welcome_offer_same_real_layouts(self):
        for rel in ("modules/settings/SettingsContent.qml",
                    "modules/welcome/Welcome.qml"):
            self.assertEqual(ui_layout_ids(rel), EXPECTED_LAYOUTS, rel)

    def test_jp_cn_not_offered_as_pure_layout(self):
        for rel in ("modules/settings/SettingsContent.qml",
                    "modules/welcome/Welcome.qml"):
            ids = ui_layout_ids(rel)
            self.assertNotIn("jp:", ids, rel)
            self.assertNotIn("cn:", ids, rel)

    def test_allowlist_covers_every_offered_layout_including_it(self):
        for layout_id in EXPECTED_LAYOUTS[1:]:
            layout, variant = layout_id.split(":", 1)
            self.assertIn((layout, variant), system.KEYBOARD_LAYOUTS,
                          layout_id)
        self.assertIn(("it", ""), system.KEYBOARD_LAYOUTS)

    def test_italian_layout_actually_applies(self):
        lines = system.keyboard_input_lines(
            {"sysKeyboardLayout": "it", "sysKeyboardVariant": ""})
        self.assertIn('    kb_layout = "it",', lines)

    def test_legacy_jp_cn_choice_not_dropped_on_update(self):
        for layout in ("jp", "cn"):
            lines = system.keyboard_input_lines(
                {"sysKeyboardLayout": layout, "sysKeyboardVariant": ""})
            self.assertIn('    kb_layout = "%s",' % layout, lines)


class ImeStatus(unittest.TestCase):
    def test_installed_via_pacman(self):
        def run(cmd, **kw):
            class R:
                returncode = 0 if cmd[-1] in ("fcitx5", "fcitx5-mozc") else 1
            return R()
        inst = ime.installed(which=lambda n: "/usr/bin/" + n, run=run)
        self.assertEqual(inst, {"fcitx5": True, "mozc": True,
                                "rime": False, "configtool": False})

    def test_installed_without_pacman_uses_files_and_binaries(self):
        inst = ime.installed(
            which=lambda n: "/usr/bin/fcitx5" if n == "fcitx5" else None,
            exists=lambda p: p.endswith("rime.conf"))
        self.assertEqual(inst, {"fcitx5": True, "mozc": False,
                                "rime": True, "configtool": False})

    def test_running_reads_proc_comm_exactly(self):
        with tempfile.TemporaryDirectory() as proc:
            for pid, comm in (("1", "init"), ("42", "fcitx5"),
                              ("43", "fcitx5-configtool")):
                os.makedirs(os.path.join(proc, pid))
                Path(proc, pid, "comm").write_text(comm + "\n")
            self.assertTrue(ime.running(proc))
            Path(proc, "42", "comm").write_text("kitty\n")
            self.assertFalse(ime.running(proc))

    def test_status_separates_installed_running_enabled(self):
        with tempfile.TemporaryDirectory() as tmp:
            with mock.patch.object(ime, "installed", return_value={
                    "fcitx5": True, "mozc": True, "rime": False,
                    "configtool": False}), \
                    mock.patch.object(ime, "running", return_value=False):
                st = ime.status(directory=tmp)
            self.assertEqual(st["missing"],
                             ["fcitx5-rime", "fcitx5-configtool"])
            self.assertFalse(st["running"])
            self.assertFalse(st["enabled"])  # instalado != ativado
            self.assertEqual(st["packages"], list(ime.PACKAGES))


class ImeEnableDisable(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name
        self.backup = mock.patch.object(
            ime, "BACKUP", os.path.join(self.dir, "backup"))
        self.backup.start()
        Path(self.dir, "windowrules.lua").write_text(
            '-- regras do usuario\nrequire("sirius-managed")\n')

    def tearDown(self):
        self.backup.stop()
        self.tmp.cleanup()

    ALL = {"fcitx5": True, "mozc": True, "rime": True, "configtool": True}

    def test_enable_refuses_without_fcitx5_and_writes_nothing(self):
        r = ime.enable(self.dir, inst={**self.ALL, "fcitx5": False})
        self.assertFalse(r["ok"])
        self.assertEqual(r["error"], "not-installed")
        self.assertFalse(os.path.exists(ime.managed_path(self.dir)))
        self.assertNotIn("sirius-ime",
                         Path(self.dir, "windowrules.lua").read_text())

    def test_enable_writes_env_autostart_and_require_once(self):
        r = ime.enable(self.dir, inst=self.ALL)
        self.assertTrue(r["ok"])
        self.assertTrue(r["restartRequired"])
        content = Path(ime.managed_path(self.dir)).read_text()
        for var, value in ime.ENV_VARS:
            self.assertIn('hl.env("%s", "%s")' % (var, value), content)
        self.assertIn('hl.on("hyprland.start"', content)
        self.assertIn('hl.exec_cmd("fcitx5 -d")', content)
        self.assertTrue(ime.enabled(self.dir))
        ime.enable(self.dir, inst=self.ALL)  # idempotente
        wr = Path(self.dir, "windowrules.lua").read_text()
        self.assertEqual(wr.count(ime.REQUIRE_LINE), 1)
        self.assertIn('require("sirius-managed")', wr)

    def test_disable_is_reversible_and_keeps_user_rules(self):
        ime.enable(self.dir, inst=self.ALL)
        r = ime.disable(self.dir)
        self.assertTrue(r["ok"])
        self.assertFalse(os.path.exists(ime.managed_path(self.dir)))
        wr = Path(self.dir, "windowrules.lua").read_text()
        self.assertNotIn("sirius-ime", wr)
        self.assertIn("-- regras do usuario", wr)
        self.assertIn('require("sirius-managed")', wr)
        self.assertFalse(ime.enabled(self.dir))
        self.assertTrue(ime.disable(self.dir)["ok"])  # de novo: ok

    def test_enabled_is_honest_about_orphan_or_tampered_file(self):
        ime.enable(self.dir, inst=self.ALL)
        Path(self.dir, "windowrules.lua").write_text("-- sem require\n")
        self.assertFalse(ime.enabled(self.dir))
        ime.enable(self.dir, inst=self.ALL)
        Path(ime.managed_path(self.dir)).write_text("-- editado a mao\n")
        self.assertFalse(ime.enabled(self.dir))


class ImeInstall(unittest.TestCase):
    NONE = {"fcitx5": False, "mozc": False, "rime": False,
            "configtool": False}
    ALL = {"fcitx5": True, "mozc": True, "rime": True, "configtool": True}

    def test_already_installed_opens_nothing(self):
        r = ime.install(which=lambda n: "/usr/bin/" + n, inst=self.ALL,
                        popen=mock.Mock(side_effect=AssertionError))
        self.assertTrue(r["already"])

    def test_no_pacman_and_no_terminal_are_honest_errors(self):
        r = ime.install(which=lambda n: None, inst=self.NONE)
        self.assertEqual((r["ok"], r["error"]), (False, "no-pacman"))
        self.assertIn("fcitx5-mozc", r["command"])
        with mock.patch.object(ime, "SETTINGS", "/nonexistent/settings.json"):
            r = ime.install(
                which=lambda n: "/usr/bin/pacman" if n == "pacman" else None,
                inst=self.NONE)
        self.assertEqual((r["ok"], r["error"]), (False, "no-terminal"))

    def test_install_opens_user_terminal_with_pacman(self):
        popen = mock.Mock()
        with mock.patch.object(ime, "SETTINGS", "/nonexistent/settings.json"), \
                mock.patch.dict(os.environ, {}, clear=True):
            r = ime.install(
                which=lambda n: "/usr/bin/" + n
                if n in ("pacman", "kitty") else None,
                inst=self.NONE, popen=popen)
        self.assertTrue(r["ok"])
        self.assertEqual(r["terminal"], "kitty")
        argv = popen.call_args[0][0]
        self.assertEqual(argv[:4], ["kitty", "-e", "sh", "-c"])
        self.assertIn("sudo pacman -S --needed fcitx5 fcitx5-mozc "
                      "fcitx5-rime fcitx5-configtool", argv[4])

    def test_wezterm_argv_shape(self):
        popen = mock.Mock()
        with mock.patch.object(ime, "SETTINGS", "/nonexistent/settings.json"), \
                mock.patch.dict(os.environ, {"TERMINAL": "wezterm"}):
            ime.install(which=lambda n: "/usr/bin/" + n
                        if n in ("pacman", "wezterm") else None,
                        inst=self.NONE, popen=popen)
        self.assertEqual(popen.call_args[0][0][:3],
                         ["wezterm", "start", "--"])


class ImeI18n(unittest.TestCase):
    def test_new_strings_in_all_seven_dictionaries(self):
        text = (ROOT / "config/I18n.qml").read_text(encoding="utf-8")
        decoder = json.JSONDecoder()
        settings = (ROOT / "modules/settings/SettingsContent.qml").read_text(
            encoding="utf-8")
        keys = ["Método de entrada (IME)", "Japonês (fcitx5 + Mozc)",
                "Chinês (fcitx5 + Rime)", "Ativar", "Desativar",
                "Rodando", "Não está rodando"]
        for key in keys:
            self.assertIn('I18n.tr("%s")' % key, settings, key)
        for lang in ("en", "es", "fr", "de", "it", "ja", "zh"):
            marker = '"%s": {' % lang
            i = text.index(marker) + len(marker) - 1
            dictionary, _ = decoder.raw_decode(text[i:])
            for key in keys:
                self.assertTrue(dictionary.get(key), (lang, key))


if __name__ == "__main__":
    unittest.main()
