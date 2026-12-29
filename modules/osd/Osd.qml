import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick
import "../../theme"
import "../../config"
import "../../components"

// OSD discreto perto da base: volume (Pipewire) e brilho (brightnessctl).
// Menu transparente, sem borda colorida, Geist, capsula preta translucida.
Item {
    id: root
    property string kind: "volume"   // volume | brightness
    property real value: 0           // 0..1
    property bool muted: false
    property bool shown: false
    property bool enteredOnce: false
    onShownChanged: if (shown) enteredOnce = true
    property bool ready: false

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool sinkMuted: sink && sink.audio ? sink.audio.muted : false

    function show(k, v, m) {
        kind = k; value = Math.max(0, Math.min(1, v)); muted = !!m
        shown = true; hideTimer.restart()
    }
    function showVolume() { show("volume", volume, sinkMuted) }
    function showBrightness() { brightProc.running = true }

    // So reage a mudancas depois da inicializacao (nao pipoca no boot)
    Timer { interval: 1500; running: true; onTriggered: root.ready = true }
    onVolumeChanged: if (ready) showVolume()
    onSinkMutedChanged: if (ready) showVolume()

    Process {
        id: brightProc
        command: ["brightnessctl", "-c", "backlight", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                // formato: device,class,current,percent,max
                const parts = text.trim().split(",")
                if (parts.length >= 4) {
                    const pct = parseFloat(parts[3])
                    if (!isNaN(pct)) root.show("brightness", pct / 100, false)
                }
            }
        }
    }
    // Brilho nao tem sinal: poll leve so pra detectar mudanca externa
    property real lastBright: -1
    property bool hasBacklight: true // desliga o poll se nao houver backlight
    Timer {
        interval: 1000; running: root.ready && root.hasBacklight; repeat: true
        onTriggered: brightPoll.running = true
    }
    Process {
        id: brightPoll
        command: ["brightnessctl", "-c", "backlight", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(",")
                if (parts.length < 4 || parts[1] !== "backlight") {
                    root.hasBacklight = false; return
                }
                if (parts.length >= 4) {
                    const pct = parseFloat(parts[3]) / 100
                    if (!isNaN(pct) && root.lastBright >= 0
                            && Math.abs(pct - root.lastBright) > 0.001)
                        root.show("brightness", pct, false)
                    if (!isNaN(pct)) root.lastBright = pct
                }
            }
        }
    }

    Timer { id: hideTimer; interval: 1600; onTriggered: root.shown = false }

    IpcHandler {
        target: "sirius-osd"
        function volume(): void { root.showVolume() }
        function brightness(): void { root.showBrightness() }
        function show(kind: string, pct: real): void { root.show(kind, pct / 100, false) }
    }

    PanelWindow {
        anchors.bottom: true
        margins.bottom: 88   // acima da dock
        implicitWidth: 344; implicitHeight: 64
        visible: root.shown || osdRect.opacity > 0.01
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlur ? "sirius:osd" : "siriusnoblur:" + "sirius:osd".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay

        Rectangle {
            id: osdRect
            anchors.fill: parent; radius: Design.radiusPill
            color: Theme.panelColor   // preto translucido, sem borda colorida
            border.width: 1; border.color: Design.hairline
            opacity: root.shown ? 1 : 0
            Behavior on opacity { NumberAnimation {
                duration: root.shown ? Motion.content : Motion.exit
                easing.type: root.shown ? Motion.easeOut : Motion.easeExit } }
            scale: root.shown ? 1
                : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
            transform: Translate {
                y: root.shown ? 0
                    : (root.enteredOnce ? -Motion.exitShift : -Motion.revealShift)
                Behavior on y { NumberAnimation {
                    duration: root.shown ? Motion.content : Motion.exit
                    easing.type: root.shown ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.shown ? Motion.overshoot : 0 } } }
            Behavior on scale { NumberAnimation {
                duration: root.shown ? Motion.content : Motion.exit
                easing.type: root.shown ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.shown ? Motion.overshoot : 0 } }
            Row {
                anchors.centerIn: parent; spacing: Design.space14
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.kind === "brightness" ? "\uf0eb"
                        : root.muted ? "\uf026" : root.value < 0.34 ? "\uf027" : "\uf028"
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.iconXl
                    color: Design.ink
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 216; height: 8; radius: 4; color: Design.trackBg
                    Rectangle {
                        width: parent.width; height: parent.height; radius: 4; color: Theme.primary
                        transformOrigin: Item.Left
                        scale: root.muted ? 0 : root.value
                        // instant: o numero muda na hora; a barra nao
                        // pode arrastar 110ms atras dele em tecla repetida
                        Behavior on scale { NumberAnimation { duration: Motion.instant; easing.type: Motion.easeSettle } }
                    }
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 46
                    text: root.muted ? I18n.tr("mudo") : Math.round(root.value * 100) + "%"
                    font.family: Config.fontFamily; font.pixelSize: Design.textBodyLg; font.weight: Design.weightLabel; color: Design.ink
                    tabular: true; horizontalAlignment: Text.AlignRight
                }
            }
        }
    }
}
