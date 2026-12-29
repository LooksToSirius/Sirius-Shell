import importlib.util
import json
import os
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "system", os.path.join(ROOT, "scripts", "system.py"))
system = importlib.util.module_from_spec(spec)
spec.loader.exec_module(system)


class Border(unittest.TestCase):
    def test_sistema_nao_gerencia(self):
        self.assertIsNone(system.border_values({"sysBorderMode": "sistema"}))
        self.assertIsNone(system.border_eval({"sysBorderMode": "sistema"}))
        self.assertNotIn("border", " ".join(
            system.border_lines({"sysBorderMode": "sistema"})))

    def test_sem_borda_e_espessura_zero(self):
        self.assertEqual(system.border_values({"sysBorderMode": "sem"}),
                         (0, None, None))
        self.assertEqual(system.border_values(
            {"sysBorderMode": "tema", "sysBorderSize": 0}), (0, None, None))
        self.assertIn("border_size = 0", system.border_eval(
            {"sysBorderMode": "sem"}))

    def test_convidado_preset_sem_wallpaper(self):
        # Sem settings: preset Sirius Noite, coral/dourado, nada de azul.
        size, active, inactive = system.border_values({})
        self.assertEqual(size, 1)
        self.assertIn("rgba(ffb4a3ee)", active)
        self.assertIn("rgba(dbc58cee)", active)
        self.assertIn("angle = 45", active)
        self.assertTrue(inactive.endswith('66)"'))

    def test_wallpaper_vermelho_laranja(self):
        with tempfile.TemporaryDirectory() as home:
            state = os.path.join(home, ".local/state/sirius-shell")
            os.makedirs(state)
            json.dump({"colors": {
                "primary": {"dark": "#ffb4aa"},
                "tertiary": {"dark": "#dfc38c"},
                "outline": {"dark": "#a08c87"},
                "background": {"dark": "#1a1110"}}},
                open(os.path.join(state, "colors.json"), "w"))
            old = system.HOME
            system.HOME = home
            try:
                size, active, inactive = system.border_values(
                    {"themeSource": "wallpaper", "sysBorderSize": 2})
            finally:
                system.HOME = old
        self.assertEqual(size, 2)
        self.assertIn("rgba(ffb4aaee)", active)
        self.assertIn("rgba(dfc38cee)", active)
        self.assertNotIn("33ccff", active)
        self.assertIn("rgba(a08c8766)", inactive)

    def test_gradiente_desligado_e_cor_fixa(self):
        _, active, _ = system.border_values(
            {"sysBorderGradient": False})
        self.assertEqual(active, '"rgba(ffb4a3ee)"')
        _, active, _ = system.border_values(
            {"sysBorderMode": "fixa", "sysBorderColor": "#12AB34"})
        self.assertEqual(active, '"rgba(12ab34ee)"')
        # Cor invalida nao injeta Lua: cai pra primaria do tema.
        _, active, _ = system.border_values(
            {"sysBorderMode": "fixa", "sysBorderColor": 'x") os.exit() --'})
        self.assertEqual(active, '"rgba(ffb4a3ee)"')

    def test_espessura_limitada_e_eval(self):
        size, _, _ = system.border_values({"sysBorderSize": 99})
        self.assertEqual(size, 4)
        snippet = system.border_eval({})
        self.assertTrue(snippet.startswith("hl.config({ general = {"))
        self.assertIn("active_border", snippet)


if __name__ == "__main__":
    unittest.main()
