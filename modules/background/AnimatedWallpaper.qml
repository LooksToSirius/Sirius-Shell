import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../config"
import "../../services"

// Wallpaper animado por shader (os seis de assets/wallpapers-shader),
// reagindo a musica pelas mesmas 96 bandas do analisador: este
// componente e mais um consumidor do Spectrum (refcount), nenhum
// processo novo de captura. As bandas sao agregadas em oito
// valores 0..1 (subgrave, grave, medio-grave, medio, presenca,
// agudo, nivel, batida) e entram como uniformes u_audio/u_audio2;
// silencio decai tudo a zero e o shader volta ao movimento calmo.
//
// Custo com teto honesto: Timer no FPS escolhido (30 ou 60),
// pausa em tela cheia e tela bloqueada, desligado some e fica o
// quadro estatico (o .jpg do mesmo shader, que tambem alimenta
// o matugen). Se o .qsb nao carregar, nada desenha e o estatico
// embaixo continua sendo o wallpaper.
Item {
    id: root
    // Monitor desta superficie (Background passa o dele).
    property var screen: null
    readonly property string shaderId: Config.wallpaperShader
    readonly property var catalog: ({
        "nebulosa-violeta": { color: Qt.vector3d(0.86, 0.80, 1.00), amount: 0.96, size: 0.44, t0: 12.0 },
        "aurora-verde":     { color: Qt.vector3d(0.85, 1.00, 0.92), amount: 0.92, size: 0.38, t0: 8.0 },
        "curvas-ambar":     { color: Qt.vector3d(1.00, 0.90, 0.72), amount: 0.95, size: 0.42, t0: 6.0 },
        "cristal-azul":     { color: Qt.vector3d(0.85, 0.94, 1.00), amount: 0.95, size: 0.42, t0: 4.0 },
        "fluxo-rosa":       { color: Qt.vector3d(1.00, 0.86, 0.92), amount: 0.94, size: 0.42, t0: 10.0 },
        "malha-turquesa":   { color: Qt.vector3d(0.82, 1.00, 0.97), amount: 0.95, size: 0.42, t0: 9.0 }
    })
    readonly property var entry: catalog[shaderId] || null
    readonly property bool fullscreenActive: {
        const tops = ToplevelManager.toplevels.values || []
        for (const t of tops) {
            if (!t || !t.fullscreen) continue
            const scr = t.screens || []
            if (scr.length === 0 || scr.indexOf(root.screen) >= 0)
                return true
        }
        return false
    }
    readonly property bool running: entry !== null
        && Config.wallpaperAnimated
        && !fullscreenActive && !SessionState.locked
    readonly property bool reactive: running && Config.wallpaperReactive

    visible: entry !== null && Config.wallpaperAnimated
    opacity: running ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 400 } }

    // Tempo do shader: avanca so rodando, no FPS escolhido.
    property real shaderTime: entry ? entry.t0 : 0
    onShaderIdChanged: shaderTime = entry ? entry.t0 : 0
    Timer {
        interval: Math.round(1000 / (Config.wallpaperFps === 60 ? 60 : 30))
        running: root.running
        repeat: true
        onTriggered: root.shaderTime += interval / 1000
    }

    // --- audio: agregacao das 96 bandas + suavizacao ---
    property var bands: [0, 0, 0, 0, 0, 0, 0, 0] // sub grave mg medio pres agudo nivel batida
    property real bassAvg: 0
    property bool spectrumHeld: false
    function syncSpectrum() {
        if (reactive && !spectrumHeld) { Spectrum.acquire(); spectrumHeld = true }
        else if (!reactive && spectrumHeld) {
            Spectrum.release(); spectrumHeld = false
            bands = [0, 0, 0, 0, 0, 0, 0, 0]
        }
    }
    onReactiveChanged: syncSpectrum()
    Component.onCompleted: syncSpectrum()
    Component.onDestruction: if (spectrumHeld) Spectrum.release()

    function rangeAvg(parts, from, to) {
        let sum = 0, n = 0
        for (let i = from; i < Math.min(to, parts.length); i++) {
            sum += parts[i]; n++
        }
        return n ? sum / n / 100 : 0
    }
    function feed(parts) {
        if (!reactive || !parts || parts.length === 0) return
        const raw = [
            rangeAvg(parts, 0, 8),    // subgrave
            rangeAvg(parts, 8, 24),   // grave
            rangeAvg(parts, 24, 44),  // medio-grave
            rangeAvg(parts, 44, 64),  // medio
            rangeAvg(parts, 64, 80),  // presenca
            rangeAvg(parts, 80, 96),  // agudo
            0, 0]
        raw[6] = Math.max(raw[1], raw[3] * 0.9, raw[5] * 0.8)
        // Batida: grave acima da media lenta dele.
        bassAvg += (raw[1] - bassAvg) * 0.04
        raw[7] = Math.max(0, Math.min(1, (raw[1] - bassAvg) * 3.2))
        const next = bands.slice()
        for (let i = 0; i < 8; i++) {
            // Ataque rapido, queda lenta: pulsa sem tremer.
            const k = raw[i] > next[i] ? 0.55 : 0.12
            next[i] += (raw[i] - next[i]) * k
            if (next[i] < 0.004) next[i] = 0
        }
        bands = next
    }
    Connections {
        target: Spectrum
        function onFrame(parts) { root.feed(parts) }
    }
    // Silencio: o Spectrum entrega 1 em cada 6 quadros assentado;
    // este decaimento garante a volta ao calmo mesmo sem quadro.
    Timer {
        interval: 100
        running: root.reactive
        repeat: true
        onTriggered: {
            const next = root.bands.slice()
            let any = false
            for (let i = 0; i < 8; i++) {
                next[i] *= 0.82
                if (next[i] < 0.004) next[i] = 0; else any = true
            }
            if (any) root.bands = next
        }
    }

    Image {
        id: logoTex
        visible: false
        source: "file://" + Quickshell.shellDir
            + "/assets/wallpapers-shader/logo-mask.png"
        asynchronous: true
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.entry !== null
        fragmentShader: root.entry
            ? "file://" + Quickshell.shellDir
              + "/assets/wallpapers-shader/shaders/"
              + root.shaderId + ".frag.qsb"
            : ""
        property vector2d u_res: Qt.vector2d(
            Math.max(1, root.width), Math.max(1, root.height))
        property real u_time: root.shaderTime
        property variant u_logo: logoTex
        property vector3d u_logo_color: root.entry
            ? root.entry.color : Qt.vector3d(1, 1, 1)
        property real u_logo_amount: root.entry ? root.entry.amount : 0
        property real u_logo_size: root.entry ? root.entry.size : 0.42
        property vector4d u_audio: Qt.vector4d(
            root.bands[1], root.bands[3], root.bands[5], root.bands[6])
        property vector4d u_audio2: Qt.vector4d(
            root.bands[0], root.bands[2], root.bands[4], root.bands[7])
        property real u_intensity: Config.wallpaperReactive
            ? Math.max(0, Math.min(1, Config.wallpaperIntensity / 100))
            : 0
    }
}
