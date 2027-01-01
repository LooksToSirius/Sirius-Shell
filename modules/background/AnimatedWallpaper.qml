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
        "nebulosa-violeta": { color: Qt.vector3d(0.86, 0.80, 1.00), amount: 0.96, size: 0.63, t0: 12.0 },
        "aurora-verde":     { color: Qt.vector3d(0.85, 1.00, 0.92), amount: 0.92, size: 0.63, t0: 8.0 },
        "curvas-ambar":     { color: Qt.vector3d(1.00, 0.90, 0.72), amount: 0.95, size: 0.63, t0: 6.0 },
        "cristal-azul":     { color: Qt.vector3d(0.85, 0.94, 1.00), amount: 0.95, size: 0.63, t0: 4.0 },
        "fluxo-rosa":       { color: Qt.vector3d(1.00, 0.86, 0.92), amount: 0.94, size: 0.63, t0: 10.0 },
        "malha-turquesa":   { color: Qt.vector3d(0.82, 1.00, 0.97), amount: 0.95, size: 0.63, t0: 9.0 }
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
    // Shader opaco cobrindo a tela: o Background esconde a imagem
    // estatica embaixo (uma composicao fullscreen a menos/frame).
    readonly property bool covering: running && opacity >= 0.99
    Behavior on opacity { NumberAnimation { duration: 400 } }

    // Tempo do shader: avanca so rodando, no FPS escolhido.
    property real shaderTime: entry ? entry.t0 : 0
    onShaderIdChanged: shaderTime = entry ? entry.t0 : 0
    Timer {
        interval: Math.round(1000 / (Config.wallpaperFps === 60 ? 60 : 30))
        running: root.running
        repeat: true
        onTriggered: {
            root.processAudio()
            root.shaderTime += interval / 1000
        }
    }

    // --- audio: agregacao das 96 bandas + suavizacao ---
    // Otimizacao sem mudar o desenho: o Spectrum entrega 60 quadros/s,
    // mas o shader so redesenha no FPS escolhido (30 ou 60). Agregar a
    // 60 Hz e reatribuir o array de bandas invalidava a cena entre
    // redesenhos. Agora feed() so guarda a referencia do quadro e a
    // agregacao roda no tick do shader, com arrays reusados e
    // uniformes publicados so quando mudam de verdade. Os coeficientes
    // sao compensados pelo numero de quadros pulados, para a resposta
    // visual (ataque, queda, decaimento) ficar a mesma.
    property real band0: 0 // subgrave
    property real band1: 0 // grave
    property real band2: 0 // medio-grave
    property real band3: 0 // medio
    property real band4: 0 // presenca
    property real band5: 0 // agudo
    property real band6: 0 // nivel
    property real band7: 0 // batida
    property var _cur: [0, 0, 0, 0, 0, 0, 0, 0]
    property var _raw: [0, 0, 0, 0, 0, 0, 0, 0]
    property var _pendingParts: null
    property real bassAvg: 0
    property bool spectrumHeld: false
    function publishBand(i, v) {
        switch (i) {
        case 0: if (Math.abs(band0 - v) > 0.004 || v === 0) band0 = v; break
        case 1: if (Math.abs(band1 - v) > 0.004 || v === 0) band1 = v; break
        case 2: if (Math.abs(band2 - v) > 0.004 || v === 0) band2 = v; break
        case 3: if (Math.abs(band3 - v) > 0.004 || v === 0) band3 = v; break
        case 4: if (Math.abs(band4 - v) > 0.004 || v === 0) band4 = v; break
        case 5: if (Math.abs(band5 - v) > 0.004 || v === 0) band5 = v; break
        case 6: if (Math.abs(band6 - v) > 0.004 || v === 0) band6 = v; break
        case 7: if (Math.abs(band7 - v) > 0.004 || v === 0) band7 = v; break
        }
    }
    function resetBands() {
        _pendingParts = null
        bassAvg = 0
        for (let i = 0; i < 8; i++) { _cur[i] = 0; publishBand(i, 0) }
    }
    function syncSpectrum() {
        if (reactive && !spectrumHeld) { Spectrum.acquire(); spectrumHeld = true }
        else if (!reactive && spectrumHeld) {
            Spectrum.release(); spectrumHeld = false
            resetBands()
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
    // Quadro do Spectrum: so guarda a referencia, sem agregar nem
    // alocar. A agregacao acontece no tick do shader.
    function feed(parts) {
        if (reactive && parts && parts.length > 0)
            _pendingParts = parts
    }
    Connections {
        target: Spectrum
        function onFrame(parts) { root.feed(parts) }
    }
    function processAudio() {
        if (!reactive) return
        const fps = Config.wallpaperFps === 60 ? 60 : 30
        const steps = 60 / fps // quadros do Spectrum por tick
        // Decaimento antigo: 0.82 a cada 100 ms, agora por tick.
        const decay = Math.pow(0.82, (1000 / fps) / 100)
        const parts = _pendingParts
        if (parts) {
            _pendingParts = null
            // Normalizacao: a media crua das bandas do cava vive em
            // 0.01..0.03 em volume normal (medido com Spotify a 50%),
            // e os coeficientes dos shaders esperam 0..1 de verdade.
            // Sem isto a reacao modulava menos de 1% e nao se sentia.
            // Raiz com ganho levanta o sinal sem tirar o silencio do
            // zero e satura em 1 na musica alta.
            const norm = v => Math.min(1, Math.sqrt(v) * 2.2)
            _raw[0] = norm(rangeAvg(parts, 0, 8))    // subgrave
            _raw[1] = norm(rangeAvg(parts, 8, 24))   // grave
            _raw[2] = norm(rangeAvg(parts, 24, 44))  // medio-grave
            _raw[3] = norm(rangeAvg(parts, 44, 64))  // medio
            _raw[4] = norm(rangeAvg(parts, 64, 80))  // presenca
            _raw[5] = norm(rangeAvg(parts, 80, 96))  // agudo
            _raw[6] = Math.max(_raw[1], _raw[3] * 0.9, _raw[5] * 0.8)
            // Batida: grave acima da media lenta dele.
            bassAvg += (_raw[1] - bassAvg) * (1 - Math.pow(0.96, steps))
            _raw[7] = Math.max(0, Math.min(1, (_raw[1] - bassAvg) * 3.2))
            // Ataque rapido, queda lenta, compensados pelos quadros
            // pulados: mesma constante de tempo da agregacao a 60 Hz.
            const kAttack = 1 - Math.pow(0.45, steps)
            const kFall = 1 - Math.pow(0.88, steps)
            for (let i = 0; i < 8; i++) {
                let cur = _cur[i] * decay
                const k = _raw[i] > cur ? kAttack : kFall
                cur += (_raw[i] - cur) * k
                _cur[i] = cur < 0.004 ? 0 : cur
                publishBand(i, _cur[i])
            }
        } else {
            // Sem quadro novo (silencio): so o decaimento, que garante
            // a volta ao movimento calmo.
            for (let i = 0; i < 8; i++) {
                const cur = _cur[i] * decay
                _cur[i] = cur < 0.004 ? 0 : cur
                publishBand(i, _cur[i])
            }
        }
    }

    Image {
        id: logoTex
        visible: false
        source: "file://" + Quickshell.shellDir
            + "/assets/wallpapers-shader/logo-mask-padded.png"
        asynchronous: true
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.entry !== null
        // Render em 70% e upscale suave: os seis shaders sao nevoa/
        // gradiente macio, a diferenca some no upscale, e o custo
        // por frame cai para ~49% dos pixels no Liverpool (fbm de
        // 5 oitavas a 1080p/60 saturava a GPU integrada).
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(
            Math.max(2, Math.round(root.width * 0.7)),
            Math.max(2, Math.round(root.height * 0.7)))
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
        property real u_logo_size: root.entry ? root.entry.size : 0.63
        property vector4d u_audio: Qt.vector4d(
            root.band1, root.band3, root.band5, root.band6)
        property vector4d u_audio2: Qt.vector4d(
            root.band0, root.band2, root.band4, root.band7)
        property real u_intensity: Config.wallpaperReactive
            ? Math.max(0, Math.min(1, Config.wallpaperIntensity / 100))
            : 0
    }
}
