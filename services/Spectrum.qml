pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"

// Fonte unica de espectro (cava): barra e widget de desktop
// compartilham o mesmo processo, com refcount de consumidores.
// Antes cada um abria seu cava (o do widget com running: true
// permanente). Configuracao (bandas/fps/cortes/sensibilidade)
// reinicia o processo explicitamente: trocar command de Process
// rodando nao reinicia no Quickshell.
Singleton {
    id: root
    signal frame(var parts)
    property int consumers: 0
    property bool procOn: false
    readonly property bool wanted: consumers > 0
    function acquire() { consumers++ }
    function release() { consumers = Math.max(0, consumers - 1) }
    function sync() { procOn = wanted }
    function restart() {
        if (!wanted) return
        procOn = false
        restartTimer.restart()
    }
    Timer { id: restartTimer; interval: 80; onTriggered: root.sync() }
    onWantedChanged: sync()
    Connections { target: Config
        function onAnalyzerFpsChanged() { root.restart() }
        function onAnalyzerBandsChanged() { root.restart() }
        function onAnalyzerLowFreqChanged() { root.restart() }
        function onAnalyzerHighFreqChanged() { root.restart() }
        function onAnalyzerHonestChanged() { root.restart() } }
    Process {
        // Modo honesto: sensitivity neutra do cava (100), sem o
        // reforco 500 que inflava o espectro aprovado.
        command: ["sh", "-c",
            "f=/tmp/sirius-cava-$$.conf; printf '[general]\\nbars=%s\\nframerate=%s\\nautosens=0\\nsensitivity=%s\\nlower_cutoff_freq=%s\\nhigher_cutoff_freq=%s\\n[input]\\nmethod=pulse\\nsource=auto\\n[output]\\nmethod=raw\\nraw_target=/dev/stdout\\ndata_format=ascii\\nascii_max_range=100\\nchannels=mono\\nmono_option=average\\n[smoothing]\\nnoise_reduction=%s\\nmonstercat=0\\nwaves=0\\n' \"$1\" \"$2\" \"$3\" \"$4\" \"$5\" > $f; exec cava -p $f",
            "sirius-cava", String(Math.max(16, Config.analyzerBands)),
            String(Math.max(10, Math.min(120, Config.analyzerFps))),
            Config.analyzerHonest ? "100" : "500",
            String(Config.analyzerLowFreq), String(Config.analyzerHighFreq),
            // honesto tambem zera a suavizacao interna do cava
            Config.analyzerHonest ? "0" : "5"]
        running: root.procOn
        stdout: SplitParser { onRead: data => {
            const parts = data.trim().split(";")
                .filter(x => x.length > 0).map(Number)
            if (parts.length > 0) root.frame(parts)
        } }
    }
}
