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
    property string trackText: ""

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool sinkMuted: sink && sink.audio ? sink.audio.muted : false

    function show(k, v, m) {
        kind = k; value = Math.max(0, Math.min(1, v)); muted = !!m
        shown = true; hideTimer.restart()
    }
    function showVolume() { show("volume", volume, sinkMuted) }
    function showLock(k, on) { show(k, on ? 1 : 0, !on) }
    function showTrack(title, artist) {
        trackText = artist ? title + " — " + artist : title
        show("track", 1, false)
    }
    Connections { target: PlayerService
        function onTrackChanged(title, artist) {
            if (root.ready && Config.playerTrackOsd && !PlayerState.open)
                root.showTrack(title, artist) } }
    Connections {
        target: Locks
        function onCapsChangedTo(on) { if (root.ready) {
            root.showLock("caps", on)
            Sounds.play(on ? "x-sirius-lock-on" : "x-sirius-lock-off") } }
        function onNumChangedTo(on) { if (root.ready) {
            root.showLock("num", on)
            Sounds.play(on ? "x-sirius-lock-on" : "x-sirius-lock-off") } }
    }
    function showBrightness() { brightProc.running = true }

    // So reage a mudancas depois da inicializacao (nao pipoca no boot)
    Timer { interval: 1500; running: true; onTriggered: root.ready = true }
    onVolumeChanged: if (ready) { showVolume()
        Sounds.volumeNote(volume, sinkMuted) }
    onSinkMutedChanged: if (ready) { showVolume()
        Sounds.volumeNote(volume, sinkMuted) }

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
    // Brilho nao tem sinal: um watcher so lendo sysfs e emitindo
    // na mudanca (antes: spawn de brightnessctl a cada segundo).
    property real lastBright: -1
    Process {
        id: brightWatch
        running: root.ready
        command: ["python3", Quickshell.shellDir + "/scripts/brightness-watch.py"]
        stdout: SplitParser {
            onRead: line => {
                let d = {}; try { d = JSON.parse(line) } catch (e) { return }
                if (d.available === false) return
                const pct = Number(d.pct)
                if (isNaN(pct)) return
                if (root.lastBright >= 0
                        && Math.abs(pct - root.lastBright) > 0.001)
                    root.show("brightness", pct, false)
                root.lastBright = pct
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

    readonly property bool isLock: kind === "caps" || kind === "num" || kind === "track"

    // Volume/brilho: embaixo, acima da borda
    PanelWindow {
        anchors.bottom: true
        margins.bottom: 88
        implicitWidth: 440; implicitHeight: 76
        visible: !root.isLock && (root.shown || bottomCapsule.opacity > 0.01)
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlurActive ? "sirius:osd" : "siriusnoblur:" + "sirius:osd".slice(7)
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
        WlrLayershell.namespace: Config.panelBlurActive ? "sirius:osd" : "siriusnoblur:" + "sirius:osd".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        OsdCapsule {
            id: topCapsule
            anchors.fill: parent
            kind: root.kind; value: root.value; muted: root.muted; trackText: root.trackText
            shown: root.shown && root.isLock; enteredOnce: root.enteredOnce
        }
    }
}
