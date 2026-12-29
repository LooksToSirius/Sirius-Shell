import QtQuick
import "../../theme"
import "../../config"

// Widget pipes: labirinto de canos coloridos crescendo (pipes.sh).
// Cores da paleta do tema; velocidade e densidade de Config.pipes*.
// Timer gated por visivel: escondido = zero CPU. Canvas pequeno,
// ~25fps, sem shader/blur — leve pro Liverpool.
Item {
    id: root
    clip: true

    readonly property int cell: 18
    readonly property var palette: [Theme.primary, Theme.secondary,
        Theme.tertiary, Qt.lighter(Theme.primary, 1.5),
        Qt.lighter(Theme.tertiary, 1.4)]
    property var pipes: []
    property int steps: 0

    function spawn() {
        const cols = Math.max(1, Math.floor(width / cell))
        const rows = Math.max(1, Math.floor(height / cell))
        return { x: Math.floor(Math.random() * cols),
                 y: Math.floor(Math.random() * rows),
                 dir: Math.floor(Math.random() * 4),
                 color: palette[Math.floor(Math.random() * palette.length)] }
    }
    function reset() {
        pipes = []
        const n = Math.max(1, Math.round(
            Math.max(0.1, Math.min(1, Config.pipesDensity)) * 10))
        for (let i = 0; i < n; i++) pipes.push(spawn())
        steps = 0
        canvas.requestPaint()
    }
    readonly property real density: Config.pipesDensity
    onDensityChanged: reset()
    onWidthChanged: reset()
    onHeightChanged: reset()
    Component.onCompleted: reset()

    Canvas {
        id: canvas
        anchors.fill: parent
        property bool clearing: true
        onPaint: {
            const ctx = getContext("2d")
            if (clearing) {
                ctx.fillStyle = Qt.rgba(0, 0, 0, 0.85)
                ctx.fillRect(0, 0, width, height)
                clearing = false
                return
            }
            const c = root.cell
            const cols = Math.max(1, Math.floor(width / c))
            const rows = Math.max(1, Math.floor(height / c))
            const dx = [1, 0, -1, 0], dy = [0, 1, 0, -1]
            ctx.lineWidth = 5
            ctx.lineCap = "round"
            for (let i = 0; i < root.pipes.length; i++) {
                const p = root.pipes[i]
                if (Math.random() < 0.3)
                    p.dir = (p.dir + (Math.random() < 0.5 ? 1 : 3)) % 4
                const nx = (p.x + dx[p.dir] + cols) % cols
                const ny = (p.y + dy[p.dir] + rows) % rows
                ctx.strokeStyle = p.color
                ctx.beginPath()
                ctx.moveTo(p.x * c + c / 2, p.y * c + c / 2)
                // wrap nao risca a tela inteira: pula o segmento
                if (Math.abs(nx - p.x) <= 1 && Math.abs(ny - p.y) <= 1)
                    ctx.lineTo(nx * c + c / 2, ny * c + c / 2)
                else
                    ctx.lineTo(p.x * c + c / 2, p.y * c + c / 2)
                ctx.stroke()
                p.x = nx; p.y = ny
            }
            root.steps++
            if (root.steps > cols * rows * 2) {
                clearing = true
                root.reset()
            }
        }
    }

    Timer {
        interval: Math.max(16, Math.round(40 / Math.max(0.2, Config.pipesSpeed)))
        repeat: true
        running: root.visible && root.width > 0 && root.height > 0
            && Config.desktopEnabled
        onTriggered: canvas.requestPaint()
    }
}
