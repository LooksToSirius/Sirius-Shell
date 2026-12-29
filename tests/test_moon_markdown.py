"""Markdown do chat da Moon (modules/moon/markdown.js) via node."""
import json
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JS = ROOT / "modules" / "moon" / "markdown.js"
PANEL = (ROOT / "modules" / "moon" / "MoonPanel.qml").read_text(encoding="utf-8")


def run(md):
    script = (
        "const m=require(%s);const md=%s;"
        "console.log(JSON.stringify({html:m.toHtml(md,{}),"
        "plain:m.toPlainText(md)}))"
        % (json.dumps(str(JS)), json.dumps(md)))
    out = subprocess.run(["node", "-e", script], capture_output=True,
                         text=True, timeout=20)
    assert out.returncode == 0, out.stderr
    return json.loads(out.stdout)


@unittest.skipUnless(shutil.which("node"), "sem node")
class MarkdownTest(unittest.TestCase):
    def test_negrito_codigo_lista(self):
        r = run("Oi **Rafael**, roda `pacman -Syu`:\n\n- um\n- dois")
        self.assertIn("<b>Rafael</b>", r["html"])
        self.assertIn("pacman -Syu", r["html"])
        self.assertIn("<ul", r["html"])
        self.assertIn("<li", r["html"])
        self.assertNotIn("**", r["plain"])
        self.assertIn("• um", r["plain"])

    def test_bloco_codigo_e_escape(self):
        r = run("```sh\nrm -rf <x> && echo \"oi\"\n```")
        self.assertIn("<pre", r["html"])
        self.assertIn("&lt;x&gt;", r["html"])
        self.assertNotIn("<x>", r["html"])
        self.assertIn('rm -rf <x> && echo "oi"', r["plain"])

    def test_html_da_mensagem_nao_injeta(self):
        r = run("<script>alert(1)</script> e [x](javascript:alert(1))")
        self.assertNotIn("<script>", r["html"])
        self.assertNotIn('href="javascript:', r["html"])

    def test_titulo_link_tabela(self):
        r = run("# Título\n\n[site](https://example.com)\n\n"
                "| A | B |\n|---|---|\n| 1 | 2 |")
        self.assertIn("<b>Título</b>", r["html"])
        self.assertIn('href="https://example.com"', r["html"])
        self.assertIn("<table", r["html"])
        self.assertIn("site (https://example.com)", r["plain"])


class PanelCopyPasteTest(unittest.TestCase):
    def test_copiar_e_colar_ligados(self):
        self.assertIn('command: ["wl-copy"]', PANEL)
        self.assertIn('command: ["wl-paste", "--no-newline"]', PANEL)
        self.assertIn("MoonMessageText", PANEL)
        self.assertIn('I18n.tr("Copiar mensagem")', PANEL)
        self.assertIn('I18n.tr("Colar")', PANEL)


if __name__ == "__main__":
    unittest.main()
