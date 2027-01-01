import QtQuick
import "../../theme"
import "../../config"
import "../../components"

// Espectro do Sirius Player: o MESMO analisador das opcoes no menu
// (AnalyzerCanvas compartilhado com a barra: estilo, cores e escala
// de Config.analyzer*), ao vivo do mesmo cava/meter. Um so: o
// central some da barra e este viaja pra direita da capa.
// levels e mutado in-place no Analyzer, entao o repaint vem do
// sinal frameReady (nada de onLevelsChanged, que nunca disparava
// e congelava o desenho). Repaint gated por visivel.
Item {
    id: root
    property var source: null   // Analyzer (frameReady + dados)
    property real lufsM: -70
    property real lufsI: -70
    property real tp: -60
    property real corr: 0
    property bool awake: false
    // Medidores nascem por limiar da morfose (0..1, dirigido pelo
    // Player): o espectro viaja sozinho, numeros chegam depois.
    property real reveal: 1
    signal tapped()
    function fmt(v, floor, digits) {
        return v <= floor ? "—" : v.toFixed(digits)
    }
    readonly property string bg: Config.analyzerBackground === "automatico"
        ? (Theme.light ? "transparent" : String(Theme.analyzerBase))
        : Config.analyzerBackground === "transparente" ? "transparent"
        : Config.analyzerBackground === "tema" ? String(Theme.surface)
        : String(Theme.analyzerBase)
    Rectangle { anchors.fill: parent; radius: Design.radiusLg
        color: root.bg; opacity: Config.analyzerBgOpacity / 100 }
    AnalyzerCanvas {
        id: canvas
        anchors.fill: parent
        anchors.margins: Design.space10
        anchors.bottomMargin: 44
        opacity: root.awake || Config.analyzerDemo ? 1 : 0.25
        Behavior on opacity { NumberAnimation {
            duration: Motion.content; easing.type: Motion.easeOut } }
        levels: root.source ? root.source.levels : []
        spectrum: root.source ? root.source.spectrum : []
        barPeak: root.source ? root.source.barPeak : []
        waveHist: root.source ? root.source.waveHist : []
        waveLine: root.source ? root.source.waveLine : []
        specHist: root.source ? root.source.specHist : []
        bands: root.source ? root.source.bands : 16
        markerColor: root.source ? root.source.markerColor : "#f1dedd"
    }
    Connections { target: root.source
        function onFrameReady() {
            if (root.visible && root.opacity > 0.01)
                canvas.requestPaint()
        } }
    // Hover frequencia/nota, mesma conta da barra.
    property string hoverLabel: ""
    Rectangle {
        anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: Design.space10
        width: hoverText.implicitWidth + 14; height: 16; radius: 8
        color: "#cc030308"; visible: opacity > 0.01
        opacity: root.hoverLabel !== "" ? 1 : 0
        Text { id: hoverText; anchors.centerIn: parent
            text: root.hoverLabel; color: "#ffffff"
            font.family: Config.fontFamily
            font.pixelSize: 10; font.bold: true } }
    MouseArea { anchors.fill: parent; hoverEnabled: true
        onClicked: root.tapped()
        onExited: root.hoverLabel = ""
        onPositionChanged: mouse => {
            const style = Config.analyzerStyle
            if (["waveform", "linha", "minimalista"].includes(style)
                    || mouse.y > height - 44) { root.hoverLabel = ""; return }
            // Inset real do desenho: margem + bandX escalado
            // (5*unit); com 5 fixo a frequencia deslocava no
            // canvas grande do player.
            const inset = Design.space10 + 5 * canvas.unit
            const t = Math.max(0, Math.min(1,
                (mouse.x - inset) / Math.max(1, width - 2 * inset)))
            const f = Config.analyzerLowFreq
                * Math.pow(Config.analyzerHighFreq / Config.analyzerLowFreq, t)
            const notes = ["C","C#","D","D#","E","F","F#","G","G#","A","A#","B"]
            const midi = Math.round(69 + 12 * Math.log2(f / 440))
            const note = notes[((midi % 12) + 12) % 12]
                + (Math.floor(midi / 12) - 1)
            root.hoverLabel = (f < 1000 ? Math.round(f) + " Hz"
                : (f/1000).toFixed(2) + " kHz") + "  " + note
        } }
    Row {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Design.space14
        anchors.bottomMargin: Design.space10
        spacing: Design.space24
        opacity: root.reveal
        transform: Translate {
            y: (1 - root.reveal) * Motion.itemShift }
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
