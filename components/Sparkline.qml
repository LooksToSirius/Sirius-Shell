import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Grafico de historico 0-100, escala fixa sem maquiagem.
// Coleta a 1 Hz, desenho a 60 fps sem repaint por quadro: o Canvas
// repinta so quando chega amostra nova (1 Hz) e o deslocamento de
// um passo entre amostras e animado por Translate, transform
// composto na GPU. O historico guarda 61 pontos para o ponto que
// sai continuar desenhado fora da esquerda durante a rolagem, sem
// faixa vazia. Estilo desligada volta ao snap.
Item {
    id: root
    property var values: []
    property color lineColor: Theme.primary
    property real shift: 0
    Layout.fillWidth: true; height: 56; clip: true
    onValuesChanged: {
        canvas.requestPaint()
        if (values.length > 1 && width > 0
                && Motion.style !== "desligada") {
            shiftAnim.stop()
            shift = width / 60
            shiftAnim.start()
        } else {
            shift = 0
        }
    }
    NumberAnimation { id: shiftAnim; target: root; property: "shift"
        to: 0; duration: 980; easing.type: Easing.Linear }
    Canvas {
        id: canvas
        anchors.fill: parent
        transform: Translate { x: root.shift }
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const values = root.values
            if (values.length < 2 || width <= 0) return
            const step = width / 60
            const x0 = width - step * (values.length - 1)
            ctx.beginPath()
            for (let i = 0; i < values.length; i++) {
                const x = x0 + i * step
                const y = height - 3 - (height - 6) * Math.max(0, Math.min(100, values[i])) / 100
                if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
            }
            ctx.strokeStyle = root.lineColor; ctx.lineWidth = 1.6
            ctx.lineJoin = "round"; ctx.stroke()
            ctx.lineTo(width, height); ctx.lineTo(x0, height); ctx.closePath()
            ctx.fillStyle = Qt.rgba(root.lineColor.r, root.lineColor.g, root.lineColor.b, 0.14)
            ctx.fill()
        }
    }
}
