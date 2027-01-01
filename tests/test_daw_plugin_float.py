import importlib.util, pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parent.parent

def load_system():
    spec = importlib.util.spec_from_file_location(
        "system", ROOT / "scripts/system.py")
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m

class DawPluginFloat(unittest.TestCase):
    def test_plugin_floats_main_tiles_in_order(self):
        lines = load_system().daw_plugin_lines()
        text = "\n".join(lines)
        # Plugin: toda janela Waveform flutua, tamanho lembrado.
        self.assertIn('name = "sirius-daw-plugin-float"', text)
        self.assertIn('match = { class = "^Waveform$" }', text)
        self.assertIn("float = true, persistent_size = true", text)
        # Principal continua tiling pelo titulo inicial provado
        # ao vivo (class Waveform, initialTitle Waveform PRO /
        # Start-up Screen).
        self.assertIn('name = "sirius-daw-main-tile"', text)
        self.assertIn(
            'initial_title = "^(Waveform PRO|Start-up Screen)$"', text)
        self.assertIn("tile = true", text)
        # Ordem importa: float primeiro, tile da principal depois.
        self.assertLess(text.index("sirius-daw-plugin-float"),
                        text.index("sirius-daw-main-tile"))

    def test_apply_hypr_emits_the_rules(self):
        src = (ROOT / "scripts/system.py").read_text(encoding="utf-8")
        self.assertIn("daw_plugin_lines()", src)

if __name__ == "__main__":
    unittest.main()
