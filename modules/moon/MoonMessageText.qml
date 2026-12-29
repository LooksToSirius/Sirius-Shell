import Quickshell
import QtQuick
import "../../theme"
import "../../config"
import "markdown.js" as Markdown

// Texto de uma mensagem: markdown renderizado e selecionavel com o
// mouse (arrastar seleciona, Ctrl+C copia o trecho). So leitura —
// editar nao, selecionar sim.
TextEdit {
    id: root
    property string markdown: ""

    function hex(c) {
        function ch(v) {
            var s = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)
            return s.length < 2 ? "0" + s : s
        }
        return "#" + ch(c.r) + ch(c.g) + ch(c.b)
    }
    // Veu translucido (surface2) composto sobre o painel: o HTML so
    // aceita cor solida, e largar o alfa viraria branco/preto chapado.
    function hexOver(fg, bg) {
        return hex(Qt.rgba(
            fg.r * fg.a + bg.r * (1 - fg.a),
            fg.g * fg.a + bg.g * (1 - fg.a),
            fg.b * fg.a + bg.b * (1 - fg.a), 1))
    }

    readOnly: true
    selectByMouse: true
    textFormat: TextEdit.RichText
    // WrapAnywhere: palavra longa (URL, caminho) quebra em vez de
    // estourar a bolha; palavra normal continua quebrando no espaco.
    // Sem lineHeight — TextEdit nao tem essa propriedade (so Text) e
    // declarar quebra o carregamento da shell inteira.
    wrapMode: TextEdit.WrapAnywhere
    color: Design.ink
    selectionColor: Theme.primary
    selectedTextColor: Theme.onPrimaryColor
    font.family: Config.fontFamily
    font.pixelSize: Design.textTitle
    text: Markdown.toHtml(markdown, {
        code: hex(Theme.primary),
        codeBg: hexOver(Design.surface3, Theme.panelColor),
        link: hex(Theme.primary),
        muted: hex(Design.muted)
    })
    onLinkActivated: link => Quickshell.execDetached(["xdg-open", link])
    Accessible.role: Accessible.StaticText
    Accessible.name: Markdown.toPlainText(markdown)
}
