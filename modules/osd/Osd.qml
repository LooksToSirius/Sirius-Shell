import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick
import "../../theme"
import "../../config"
import "../../components"
import "../../services"

// OSD discreto perto da base: volume (Pipewire) e brilho (brightnessctl).
// Menu transparente, sem borda colorida, Geist, capsula preta translucida.
Item {
    id: root
    property string kind: "volume"   // volume | brightness | caps | num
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
    function showLock(k, on) { show(k, on ? 1 : 0, !on) }
    Connections {
        target: Locks
        function onCapsChangedTo(on) { if (root.ready) root.showLock("caps", on) }
        function onNumChangedTo(on) { if (root.ready) root.showLock("num", on) }
    }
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
        function showValue(kind: string, pct: real): void { root.show(kind, pct / 100, false) }
    }

    readonly property bool isLock: kind === "caps" || kind === "num"

    // Volume/brilho: embaixo, acima da dock
    PanelWindow {
        anchors.bottom: true
        margins.bottom: 88
        implicitWidth: 440; implicitHeight: 76
        visible: !root.isLock && (root.shown || bottomCapsule.opacity > 0.01)
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlur ? "sirius:osd" : "siriusnoblur:" + "sirius:osd".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        OsdCapsule {
            id: bottomCapsule
            anchors.fill: parent
            kind: root.kind; value: root.value; muted: root.muted
            shown: root.shown && !root.isLock; enteredOnce: root.enteredOnce
        }
    }

    // Caps/Num Lock: em cima, embaixo do analisador
    PanelWindow {
        anchors.top: true
        margins.top: 76
        implicitWidth: 440; implicitHeight: 76
        visible: root.isLock && (root.shown || topCapsule.opacity > 0.01)
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlur ? "sirius:osd" : "siriusnoblur:" + "sirius:osd".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        OsdCapsule {
            id: topCapsule
            anchors.fill: parent
            kind: root.kind; value: root.value; muted: root.muted
            shown: root.shown && root.isLock; enteredOnce: root.enteredOnce
        }
    }
}
