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
        id: cavaProc
        // Modo honesto: sensitivity neutra do cava (100), sem o
        // reforco 500 que inflava o espectro aprovado.
        command: ["sh", "-c",
            "f=/tmp/sirius-cava-$$.conf; printf '[general]\\nbars=%s\\nframerate=%s\\nautosens=0\\nsensitivity=%s\\nlower_cutoff_freq=%s\\nhigher_cutoff_freq=%s\\n[input]\\nmethod=pulse\\nsource=auto\\n[output]\\nmethod=raw\\nraw_target=/dev/stdout\\ndata_format=ascii\\nascii_max_range=100\\nchannels=mono\\nmono_option=average\\n[smoothing]\\nnoise_reduction=%s\\nmonstercat=0\\nwaves=0\\n' \"$1\" \"$2\" \"$3\" \"$4\" \"$5\" > $f; exec cava -p $f",
            "sirius-cava", String(Math.max(16, Config.analyzerBands)),
            String(Math.max(10, Math.min(120, Config.analyzerFps))),
            Config.analyzerHonest ? "100" : "500",
            String(Config.analyzerLowFreq), String(Config.analyzerHighFreq),
            // honesto tambem zera a suavizacao interna do cava.
            // O sexto argumento faltava: noise_reduction nascia vazio.
            Config.analyzerHonest ? "0" : "5"]
        running: root.procOn
        // Silencio assentado nao precisa acordar os consumidores a
        // 60 FPS: pico cru no piso por ~1,5 s entrega 1 em cada 6
        // quadros (onset detectado em <=100 ms). O cava segue no
        // framerate configurado; quem descansa e o QML.
        property int quietFrames: 0
        // Buffer reusado: consumidores leem o quadro de forma
        // sincrona no sinal (analisador e widget), ninguem guarda
        // a referencia. Alocar array de 128 numeros a 60 FPS era
        // pressao de GC no processo inteiro.
        property var partsBuf: []
        stdout: SplitParser { onRead: data => {
            // parse manual: split/filter/map alocava 3 arrays/quadro
            const parts = cavaProc.partsBuf
            let count = 0
            let cur = 0, has = false, peak = 0
            for (let i = 0; i < data.length; i++) {
                const c = data.charCodeAt(i)
                if (c >= 48 && c <= 57) { cur = cur * 10 + (c - 48); has = true }
                else if (has) { parts[count++] = cur; if (cur > peak) peak = cur
                                cur = 0; has = false }
            }
            if (has) { parts[count++] = cur; if (cur > peak) peak = cur }
            if (count === 0) return
            parts.length = count
            if (peak <= 3) {
                cavaProc.quietFrames++
                if (cavaProc.quietFrames > 90 && cavaProc.quietFrames % 6 !== 0)
                    return
            } else cavaProc.quietFrames = 0
            root.frame(parts)
        } }
    }
}
