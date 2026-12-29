import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Grafico de historico 0-100, escala fixa sem maquiagem.
Canvas {
    property var values: []
    property color lineColor: Theme.primary
    Layout.fillWidth: true; height: 56
    onValuesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        if (values.length < 2 || width <= 0) return
        const step = width / 59
        const x0 = width - step * (values.length - 1)
        ctx.beginPath()
        for (let i = 0; i < values.length; i++) {
            const x = x0 + i * step
            const y = height - 3 - (height - 6) * Math.max(0, Math.min(100, values[i])) / 100
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
        }
        ctx.strokeStyle = lineColor; ctx.lineWidth = 1.6
        ctx.lineJoin = "round"; ctx.stroke()
        ctx.lineTo(width, height); ctx.lineTo(x0, height); ctx.closePath()
        ctx.fillStyle = Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.14)
        ctx.fill()
    }
}
// Barra de nucleo/medidor com rotulo e valor.
