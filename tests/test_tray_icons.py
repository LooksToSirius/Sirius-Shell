import os, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f: return f.read()

class TrayIcons(unittest.TestCase):
    def test_bar_tray_icon_paints(self):
        # Com cache ligado e carga assincrona o slot do tray era
        # reservado mas o icone nunca pintava (Spotify tocando,
        # tray vazio). O delegate precisa decodificar na hora.
        bar = read("modules/bar/Bar.qml")
        # Lego: a capsula do tray e um componente por tipo, com
        # objectName da instancia (tray, tray#2, ...).
        i = bar.index('objectName: entry.id || "tray"')
        seg = bar[i:i+2600]
        self.assertIn("source: modelData.icon", seg)
        self.assertIn("cache: false", seg)
        self.assertIn("asynchronous: false", seg)
        # 48 cobre o tamanho maximo configuravel do icone.
        self.assertIn("sourceSize.width: 48", seg)
    def test_registered_item_never_hidden(self):
        # Esconder o Spotify com a capsula de midia visivel fazia
        # o icone desaparecer com a musica tocando.
        bar = read("modules/bar/Bar.qml")
        self.assertNotIn("trayItemHidden", bar)
        self.assertIn("SystemTray.items.values.length > 0", bar)
    def test_dock_tray_icon_paints(self):
        dock = read("modules/dock/Dock.qml")
        i = dock.index("SystemTray.items")
        seg = dock[i:i+1200]
        self.assertIn("cache: false", seg)
        self.assertIn("asynchronous: false", seg)
if __name__ == "__main__":
    unittest.main()
