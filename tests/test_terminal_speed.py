"""Terminal rapido: init cacheado, autosuggest sem spawn por tecla,
Kitty em instancia unica.

Medido na lata do autor (2027-01-01): eval do atuin 58ms contra 30ms
do cache compilado; `atuin search` ~45ms a cada tecla na estrategia
de autosuggest do atuin; Kitty novo ~865ms fixos contra ~20ms de
janela nova numa instancia viva (servidor hidden ~61MB PSS).
"""
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "terminal", ROOT / "scripts" / "terminal.py")
terminal = importlib.util.module_from_spec(spec)
spec.loader.exec_module(terminal)


def plugin(pid):
    return next(p for p in terminal.ZSH_PLUGINS if p[0] == pid)


class TerminalSpeedTest(unittest.TestCase):
    def test_zoxide_e_atuin_usam_cache(self):
        for pid in ("zoxide", "atuin"):
            lines = plugin(pid)[3]
            self.assertTrue(
                any("_sirius_init_cache" in line for line in lines), pid)
            self.assertFalse(
                any(line.startswith('eval "$(') for line in lines), pid)

    def test_autosuggest_sem_atuin_por_tecla(self):
        lines = plugin("atuin")[3]
        self.assertIn(
            "ZSH_AUTOSUGGEST_STRATEGY=(history completion)", lines)

    def test_helper_no_bloco(self):
        self.assertTrue(any("_sirius_init_cache()" in line
                            for line in terminal.INIT_CACHE_HELPER))
        src = (ROOT / "scripts" / "terminal.py").read_text(
            encoding="utf-8")
        self.assertIn("lines.extend(INIT_CACHE_HELPER)", src)

    def test_kitty_instancia_unica(self):
        src = (ROOT / "scripts" / "terminal.py").read_text(
            encoding="utf-8")
        self.assertIn("kitty --single-instance", src)
        self.assertIn("--start-as=hidden", src)


if __name__ == "__main__":
    unittest.main()
