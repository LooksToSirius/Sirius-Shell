import QtQuick
import "../../theme"
import "../../config"
import "../../components"

// Espectro do Sirius Player: o analisador da barra em tamanho grande,
// montanha solida com cor por volume (mesma linguagem do
// analisador aprovado), sobre fundo preto #030308, com a fileira
// de medidores honestos embaixo: LUFS momentary/integrated, true
// peak e correlacao. Sem numero inventado: sem medicao, "—".
//
// Contrato com a implementacao: levels (0..1 por banda, mesmo
// vetor do Analyzer), lufsM/lufsI/tp/corr reais do meter.py.
// Este componente nao abre processo nenhum: quem alimenta e o
// Analyzer (um cava, um meter, sem duplicar).
Item {
    id: root
    property var levels: []
    property real lufsM: -70
    property real lufsI: -70
    property real tp: -60
    property real corr: 0
    property bool awake: true
    signal tapped()
    // Cor por volume: rampa fria->quente derivada do tema nao;
    // o analisador usa LUT propria, aqui uma rampa equivalente
    // simplificada (implementacao pode injetar a LUT real).
    function ramp(t) {
        const stops = [[0.10, "#2b1a6e"], [0.35, "#6d28d9"],
                       [0.55, "#c026d3"], [0.75, "#f43f5e"],
                       [0.92, "#fb923c"], [1.0, "#fde68a"]]
        for (let i = 1; i < stops.length; i++) {
            if (t <= stops[i][0]) {
                const a = stops[i-1], b = stops[i]
                const f = (t - a[0]) / Math.max(0.001, b[0] - a[0])
                const ca = Qt.color(a[1]), cb = Qt.color(b[1])
                return Qt.rgba(ca.r + (cb.r-ca.r)*f,
                               ca.g + (cb.g-ca.g)*f,
                               ca.b + (cb.b-ca.b)*f, 1)
            }
        }
        return Qt.color(stops[stops.length-1][1])
    }
    function fmt(v, floor, digits) {
        return v <= floor ? "—" : v.toFixed(digits)
    }
    Rectangle { anchors.fill: parent; radius: Design.radiusLg
        color: "#030308" }
    MouseArea { anchors.fill: parent
        onClicked: root.tapped() }
    Canvas {
        id: canvas
        anchors.fill: parent
        anchors.margins: Design.space10
        anchors.bottomMargin: 44
        renderStrategy: Canvas.Threaded
        opacity: root.awake ? 1 : 0.25
        Behavior on opacity { NumberAnimation {
            duration: Motion.content; easing.type: Motion.easeOut } }
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const lv = root.levels
            if (!lv || lv.length < 2) {
                // Linha de silencio: nao finge medicao.
                ctx.strokeStyle = "rgba(241,222,221,0.28)"
                ctx.lineWidth = 2
                ctx.beginPath()
                ctx.moveTo(width * 0.22, height / 2)
                ctx.lineTo(width * 0.78, height / 2)
                ctx.stroke()
                return
            }
            const n = lv.length, base = height - 2
            const maxH = height - 6, step = width / (n - 1)
            for (let i = 0; i < n - 1; i++) {
                const a = Math.max(0, Math.min(1, lv[i] || 0))
                const b = Math.max(0, Math.min(1, lv[i+1] || 0))
                ctx.fillStyle = root.ramp((a + b) / 2)
                ctx.beginPath()
                ctx.moveTo(i * step, base)
                ctx.lineTo(i * step, base - a * maxH)
                ctx.lineTo((i+1) * step, base - b * maxH)
                ctx.lineTo((i+1) * step, base)
                ctx.closePath(); ctx.fill()
            }
        }
        Connections { target: root
            function onLevelsChanged() { canvas.requestPaint() } }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }
    Row {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Design.space14
        anchors.bottomMargin: Design.space10
        spacing: Design.space24
        Repeater {
            model: [
                { label: "LUFS-M", value: root.fmt(root.lufsM, -69.9, 1) },
                { label: "LUFS-I", value: root.fmt(root.lufsI, -69.9, 1) },
                { label: "TP dBTP", value: root.fmt(root.tp, -59.9, 1) },
                { label: I18n.tr("Correlação"),
                  value: root.awake ? root.corr.toFixed(2) : "—" }
            ]
            Column {
                required property var modelData
                spacing: 0
                Label { text: modelData.label
                    font.pixelSize: Design.textMicro
                    font.weight: Design.weightStrong
                    color: "#9a90b8" }
                Label { text: modelData.value; tabular: true
                    font.pixelSize: Design.textTitleLg
                    font.weight: Design.weightStrong
                    color: "#f4f1ff" }
            }
        }
    }
}
