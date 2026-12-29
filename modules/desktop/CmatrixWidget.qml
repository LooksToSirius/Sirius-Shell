import QtQuick
import "../../theme"
import "../../config"

// Widget cmatrix: chuva de caracteres (katakana + digitos) em Canvas.
// Cor do tema (primaria) ou verde classico; velocidade, densidade e
// tamanho vem de Config.cmatrix*. Timer gated por visivel: escondido
// (desktop desligado, widget removido, janela oculta) = zero CPU.
// Leve pro Liverpool: canvas pequeno, ~20fps, sem shader/blur.
Item {
    id: root
    clip: true

    readonly property int glyph: Math.max(8, Math.round(Config.cmatrixSize))
    readonly property color rain: Config.cmatrixColor === "verde"
        ? "#00e63c" : Theme.primary
    readonly property color head: Qt.lighter(rain, 1.9)
    readonly property string chars:
        "アィウェオカキクケコサシスセソタチツテトナニヌネノ0123456789"

    property var drops: []
    property int cols: 0

    function reset() {
        cols = Math.max(1, Math.floor(width / glyph))
        const rows = Math.max(1, Math.floor(height / glyph))
        const next = []
        for (let i = 0; i < cols; i++)
            next.push(Math.floor(Math.random() * rows * 1.5) - rows / 2)
        drops = next
        canvas.requestPaint()
    }
    onWidthChanged: reset()
    onHeightChanged: reset()
    onGlyphChanged: reset()
    Component.onCompleted: reset()

    Canvas {
        id: canvas
        anchors.fill: parent
        // Fundo escuro proprio: a trilha desvanece sobre ele, nao
        // sobre o wallpaper (senao acumula sujeira translucida).
        onPaint: {
            const ctx = getContext("2d")
            const g = root.glyph
            ctx.fillStyle = Qt.rgba(0, 0, 0, 0.16)
            ctx.fillRect(0, 0, width, height)
            ctx.font = g + "px '" + Config.sysMonoFont + "', monospace"
            ctx.textBaseline = "top"
            const rows = Math.max(1, Math.floor(height / g))
            const density = Math.max(0.05, Math.min(1, Config.cmatrixDensity))
            for (let i = 0; i < root.cols; i++) {
                if (Math.random() > density && root.drops[i] < 0) continue
                const y = root.drops[i]
                const ch = root.chars.charAt(
                    Math.floor(Math.random() * root.chars.length))
                // Cabeca clara, corpo na cor da chuva
                ctx.fillStyle = root.head
                ctx.fillText(ch, i * g, y * g)
                ctx.fillStyle = root.rain
                ctx.fillText(root.chars.charAt(
                    Math.floor(Math.random() * root.chars.length)),
                    i * g, (y - 1) * g)
                root.drops[i] = y + 1
                if (y > rows && Math.random() > 0.976)
                    root.drops[i] = Math.floor(Math.random() * -rows / 2)
            }
        }
    }

    Timer {
        interval: Math.max(24, Math.round(50 / Math.max(0.2, Config.cmatrixSpeed)))
        repeat: true
        running: root.visible && root.width > 0 && root.height > 0
            && Config.desktopEnabled
        onTriggered: canvas.requestPaint()
    }
}
