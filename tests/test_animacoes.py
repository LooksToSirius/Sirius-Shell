"""Animacoes lisas: superficies pesadas mapeadas, sombra fora da morfose.

Medido na Liverpool em 2027-01-01 com captura de quadros: desmapear
o painel fazia reabrir congelar ~450ms em todos os estilos; mapeado
com mascara vazia, abertura sem gap acima de ~35ms.
"""
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(*parts):
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as f:
        return f.read()


class SuperficiesMapeadasTest(unittest.TestCase):
    def test_painel_e_tarefas_mapeados_com_mascara_vazia(self):
        # Painel principal segue mapeado (abertura sem freeze);
        # tarefas virou sob demanda pra nao morar na RAM fechado
        # (memoria em repouso, 2027-01-01): nasce no clique via
        # Loader da barra e descarrega ao fechar.
        src = read("modules", "panel", "Panel.qml")
        self.assertIn("prewarmed", src)
        self.assertIn("mask: Region", src)
        self.assertNotIn("visible: open ||", src)
        tasks = read("modules", "taskmanager", "TaskManager.qml")
        self.assertIn("mask: Region", tasks)
        bar = read("modules", "bar", "Bar.qml")
        self.assertIn("id: taskManagerLoader", bar)

    def test_superficies_leves_mapeadas(self):
        for path in (("modules", "launcher", "Launcher.qml"),
                     ("modules", "powermenu", "PowerMenu.qml")):
            src = read(*path)
            self.assertIn("visible: true", src, path)
            self.assertIn("mask: Region", src, path)

    def test_sombra_fora_da_morfose_com_fade(self):
        morph = read("components", "MorphSurface.qml")
        self.assertIn("shadow: !morphing", morph)
        surface = read("components", "SiriusSurface.qml")
        self.assertIn("shadowOpacity: root.shadowFade", surface)

    def test_gerenciador_reusa_linhas_e_cache(self):
        src = read("modules", "taskmanager", "TaskManager.qml")
        self.assertIn("entryCache", src)
        self.assertIn("rowsTick", src)
        self.assertIn("reuseItems: true", src)


if __name__ == "__main__":
    unittest.main()
