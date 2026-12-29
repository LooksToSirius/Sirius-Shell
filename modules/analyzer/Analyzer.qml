// Analisador da Sirius Shell — estilos selecionaveis + modulos laterais.
// Estilos: espectro (MiniMeters Color Bars, cor por volume, padrao
// fiel ao aprovado), fft (linha+preenchimento), barras, espelhado,
// pontos, ondas, espectrograma, waveform (estereo real via meter.py),
// linha (osciloscopio real), circular (radial), minimalista.
// FPS/bandas/escala/ganho/suavizacao/fundo: Config.analyzer*.
// Modulos ao redor (Config.analyzerModulesLeft/Right, ordem persistida):
// tp, lufs, correlacao, pico-lr, rms, faixa, mini.
// Processos cava/meter so com Config.analyzerEnabled (nao duplicar o atual).
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import QtQuick
import "../../theme"
import "../../config"
import "../../services"
PanelWindow {
    id: root
    signal tapped()
    // Fullscreen de verdade (video, jogo) esconde o analisador: ele e
    // uma janela layer separada da barra e ficava flutuando por cima
    // do video. Estado vem do toplevel Wayland (evento, sem polling);
    // maximizada nao e fullscreen e nao esconde. Limitado ao monitor
    // desta janela via t.screens.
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
    readonly property bool surfaceShown: (Config.analyzerEnabled
        || Config.analyzerDemo) && !fullscreenActive
    visible: surfaceShown || surface.opacity > 0.01
    // Estilo Windows: analisador integrado a taskbar de baixo, a esquerda
    readonly property bool winMode: Config.dockEnabled
        && Config.dockStyle === "tarefas"
    anchors.top: !winMode && Config.barPosition !== "bottom"
    anchors.bottom: winMode || Config.barPosition === "bottom"
    anchors.left: winMode
    margins.top: Config.barOpt("margin")
    margins.bottom: winMode ? 0 : Config.barOpt("margin")
    margins.left: winMode ? 12 : 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "sirius:analyzer"
    readonly property string style: Config.analyzerStyle
    // Fundo efetivo: automatico segue a aparencia (escuro = preto
    // aprovado #030308, claro = transparente); escolha manual vence.
    readonly property string effectiveBackground:
        Config.analyzerBackground === "automatico"
            ? (Theme.light ? "transparente" : "preto")
            : Config.analyzerBackground
    readonly property string markerColor:
        effectiveBackground === "preto" ? "#f1dedd" : String(Theme.textColor)
    readonly property bool minimal: style === "minimalista"
    // Minimalista = so modulos; se nao ha modulo visivel (medidores
    // desligados/removidos) mostra LUFS/TP compacto em vez de sumir.
    readonly property bool minimalFallback: minimal
        && Config.analyzerModules("left").length === 0
        && Config.analyzerModules("right").length === 0
    readonly property int centerW: minimal ? (minimalFallback ? 150 : 0)
        : winMode ? Math.min(Config.analyzerWidth, 240)
        : Config.analyzerWidth
    implicitWidth: minimalFallback ? 166 : Config.analyzerTotalWidth(winMode)
    implicitHeight: winMode ? Config.dockOpt("iconSize") + 28
        : Config.barOpt("thickness")
    property var spectrum: []
    property var hold: []
    property var barPeak: []
    property var waveHist: []
    property var waveLine: []
    property var specHist: []
    readonly property int bands: Math.max(16, Config.analyzerBands)
    readonly property int fps: Math.max(10, Math.min(120, Config.analyzerFps))
    readonly property bool honest: Config.analyzerHonest
    readonly property color accent: Theme.primary
    property real energy: 0
    property bool awake: true
    property real agc: 1
    property real lufs: -70
    property real lufsM: -70
    property real lufsI: -70
    property real lra: 0
    property string meterStatus: "ok"
    property bool statsWanted: false
    property real peak: -70
    property real shown: -70
    property real corr: 0
    property real tp: -60
    property real peakL: -60
    property real peakR: -60
    property real rms: -60
    property string hoverLabel: ""
    // Ultimo texto nao-vazio: o rotulo desvanece com o texto
    // retido, sem a pilula encolher vazia durante a saida.
    property string hoverShown: ""
    onHoverLabelChanged: if (hoverLabel !== "") hoverShown = hoverLabel
    property int frameCount: 0
    property int waveCount: 0
    property var bandMax: []
    // Performance (auditoria item 2): niveis 0..1 calculados uma vez
    // por quadro e reusados por todos os estilos (antes cada estilo
    // chamava lvlOf/log10 varias vezes por banda); buffers ping-pong
    // em vez de alocar arrays novos a 60 FPS; fatores edge*tilt em
    // cache (antes 2 exp() por banda por quadro).
    property var levels: []
    property var rawBuf: []
    property var bufA: []
    property var bufB: []
    property var factors: []
    property string factorKey: ""
    // CPU com audio (onda 3): geometria x do espectro em cache por
    // (largura, bandas), y reusado, e topo sujo do quadro para
    // repintar so a faixa que mudou (markDirty), nao a capsula toda.
    property var specXs: []
    property string specXsKey: ""
    property var specYs: []
    property real dirtyTop: 1
    readonly property bool lvlLinear: Config.analyzerScale === "linear"
    readonly property real lvlRange: Config.analyzerScale === "db30" ? 30
        : Config.analyzerScale === "db60" ? 60 : 42
    property int quietFrames: 0
    // Processos: trocar comando de um Process rodando NAO reinicia
    // no Quickshell -- era por isso que FPS/bandas nao pegavam.
    // Reinicio explicito sempre que fps/bandas/cortes mudam.
    property bool meterOn: false
    property bool spectrumHeld: false
    readonly property bool meterWanted: Config.analyzerEnabled && !Config.analyzerDemo
    readonly property bool cavaWanted: meterWanted && style !== "minimalista"
    function syncProcs() {
        meterOn = meterWanted
        if (cavaWanted && !spectrumHeld) { Spectrum.acquire(); spectrumHeld = true }
        else if (!cavaWanted && spectrumHeld) { Spectrum.release(); spectrumHeld = false }
    }
    function restartMeter() { meterOn = false; restartTimer.restart() }
    Timer { id: restartTimer; interval: 80; onTriggered: root.syncProcs() }
    onMeterWantedChanged: syncProcs()
    onCavaWantedChanged: syncProcs()
    // FPS vai por stdin pro meter (sem reiniciar): reiniciar o
    // processo zerava o LUFS integrated sem avisar.
    onFpsChanged: if (meterProc.running) meterProc.write("fps " + root.fps + "\n")
    onBandsChanged: { spectrum = []; hold = []; barPeak = []; specHist = []
        bandMax = []; levels = []; rawBuf = []; bufA = []; bufB = []
        factors = []; factorKey = ""; quietFrames = 0 }
    // O meter so calcula/emite WAVE e CORR se algum estilo/modulo
    // visivel consome: espectro com TP/LUFS nao precisa de nenhum
    // dos dois, e era esse loop Python a 60 Hz que custava 28%.
    property bool meterProcReady: false
    function syncMeterNeeds() {
        if (!root.meterProcReady || !meterProc.running) return
        const mods = Config.analyzerModules("left")
            .concat(Config.analyzerModules("right"))
        const wave = root.style === "waveform" || root.style === "linha"
        const corr = mods.indexOf("correlacao") >= 0
            || mods.indexOf("pico-lr") >= 0 || mods.indexOf("rms") >= 0
        meterProc.write("needs " + (wave ? 1 : 0) + " " + (corr ? 1 : 0) + "\n")
    }
    onStyleChanged: { syncMeterNeeds(); canvas.requestPaint() }
    Connections { target: Config
        function onAnalyzerModulesLeftChanged() { root.syncMeterNeeds() }
        function onAnalyzerModulesRightChanged() { root.syncMeterNeeds() } }
    Connections { target: Spectrum
        function onFrame(parts) { root.feedSpectrum(parts) } }
    Component.onCompleted: syncProcs()
    Component.onDestruction: if (spectrumHeld) Spectrum.release()
    IpcHandler { target: "sirius-analyzer"
        function status(): string {
            return JSON.stringify({ style: root.style, fps: root.fps,
                bands: root.bands, frames: root.frameCount,
                waveFrames: root.waveCount, awake: root.awake,
                minimalFallback: root.minimalFallback,
                lufs: Math.round(root.lufs * 10) / 10,
                lufsM: Math.round(root.lufsM * 10) / 10,
                lufsI: Math.round(root.lufsI * 10) / 10,
                lra: Math.round(root.lra * 10) / 10,
                meterStatus: root.meterStatus,
                tp: Math.round(root.tp * 10) / 10,
                bandMax: root.bandMax.map(v => Math.round((v || 0) * 100) / 100) }) }
        function resetStats(): string {
            root.frameCount = 0; root.waveCount = 0; root.bandMax = []
            root.statsWanted = true
            return "ok" }
        function resetLufs(): string { root.resetLufs(); return "ok" } }
    function resetLufs() {
        // Zera o integrated: meter.py reinicia o ffmpeg ebur128.
        if (meterProc.running) meterProc.write("reset\n")
        root.lufsI = -70; root.lra = 0; root.peak = root.lufs
    }
    Behavior on shown { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
    readonly property var player: Mpris.players.values.length > 0
        ? Mpris.players.values[0] : null
    Process {
        id: meterProc
        command: ["python3", Quickshell.shellDir + "/modules/analyzer/meter.py", String(root.fps)]
        running: root.meterOn
        stdinEnabled: true
        onRunningChanged: if (running) { root.meterProcReady = true
            root.syncMeterNeeds() }
        stdout: SplitParser { onRead: data => {
            const a = data.trim().split(" ")
            if (a[0] === "STATUS") { root.meterStatus = a[1] || "ok" }
            else if (a[0] === "LUFS") { const v = parseFloat(a[1])
                // Silencio = piso -70: a leitura CAI, nao congela
                // nem e descartada (bug apontado na auditoria).
                if (!isNaN(v)) { const nv = Math.max(-70, v)
                    if (nv !== root.lufs) { root.lufs = nv
                        if (Math.abs(nv - root.shown) >= 0.95) root.shown = nv }
                    if (root.lufs > root.peak) root.peak = root.lufs
                    if (root.lufs > -45 && !root.awake) { root.awake = true; sleepTimer.restart() } }
                const ntp = parseFloat(a[2]); if (ntp !== root.tp) root.tp = ntp
                if (a.length >= 6) { const nm = parseFloat(a[3])
                    const ni = parseFloat(a[4]); const nl = parseFloat(a[5])
                    if (nm !== root.lufsM) root.lufsM = nm
                    if (ni !== root.lufsI) root.lufsI = ni
                    if (nl !== root.lra) root.lra = nl } }
            else if (a[0] === "CORR") { const nc = parseFloat(a[1])
                if (nc !== root.corr) root.corr = nc
                if (a.length >= 6) { const nl2 = parseFloat(a[2])
                    const nr2 = parseFloat(a[3]); const nrm = parseFloat(a[4])
                    if (nl2 !== root.peakL) root.peakL = nl2
                    if (nr2 !== root.peakR) root.peakR = nr2
                    if (nrm !== root.rms) root.rms = nrm } }
            else if (a[0] === "WAVE") {
                if (root.style !== "waveform" && root.style !== "linha") return
                root.waveCount++
                const vals = a.slice(1).map(Number)
                let l = 0, r = 0
                const signed = []
                for (let i = 0; i + 2 < vals.length; i += 3) {
                    l = Math.max(l, vals[i]); r = Math.max(r, vals[i+1] || 0)
                    signed.push(vals[i+2]) }
                root.waveLine = signed
                const h = root.waveHist.slice(-119); h.push({l: l, r: r})
                root.waveHist = h
                if (root.awake && (root.style === "waveform" || root.style === "linha"))
                    canvas.requestPaint()
            } } }
    }
    Timer { id: sleepTimer; interval: 2500; onTriggered: root.awake = false }
    // Peak hold com decaimento de 0.5 dB/s (antes resetava pro
    // valor atual a cada 3s, perdendo o pico sem avisar).
    Timer { interval: 250; running: root.meterOn; repeat: true
        onTriggered: root.peak = Math.max(root.lufs, root.peak - 0.125) }
    function feedSpectrum(parts) {
        const n = root.bands
        if (!parts || parts.length === 0) return
        root.frameCount++
        // Nunca descartar/truncar: se o cava entregar outra contagem
        // (troca de bandas em voo), reamostra -- max-pool descendo,
        // interpolacao subindo. Todas as bandas contribuem.
        const exact = parts.length === n
        const srcVal = i => {
            if (parts.length > n) {
                const lo = Math.floor(i * parts.length / n)
                const hi = Math.max(lo + 1, Math.ceil((i + 1) * parts.length / n))
                let m = 0
                for (let j = lo; j < hi; j++) m = Math.max(m, parts[j] || 0)
                return m
            }
            const x = i * (parts.length - 1) / Math.max(1, n - 1)
            const lo = Math.floor(x), hi = Math.min(parts.length - 1, lo + 1)
            return (parts[lo] || 0) + ((parts[hi] || 0) - (parts[lo] || 0)) * (x - lo)
        }
        const prev = root.spectrum
        if (root.rawBuf.length !== n) root.rawBuf = new Array(n)
        const raw = root.rawBuf
        const release = Math.max(0.05, 1 - Config.analyzerSmoothing / 100)
        const gain = Config.analyzerGain / 100
        let peakBand = 0, srcPeak = 0
        const honest = Config.analyzerHonest
        // Visual aprovado tem maquiagem (reforco de pontas +
        // inclinacao); modo honesto mostra o cava como ele e.
        // edge*tilt so depende de (n, honest): cache, nao exp/quadro.
        const fkey = n + "|" + honest
        if (root.factorKey !== fkey) {
            root.factorKey = fkey
            const f = new Array(n)
            for (let i = 0; i < n; i++)
                f[i] = honest ? 1
                    : (1 + 0.7 * Math.exp(-i / 2.5)
                        + 1.1 * Math.exp(-(n - 1 - i) / 3))
                      * Math.exp(-0.48 * i / n)
            root.factors = f
        }
        const factors = root.factors
        const amp = (honest ? 1 : root.agc) * gain
        for (let i = 0; i < n; i++) {
            const sv = exact ? (parts[i] || 0) : srcVal(i)
            if (sv > srcPeak) srcPeak = sv
            const v = Math.max(0, sv - 1) * factors[i] * amp
            const old = prev[i] || 0
            if (honest) raw[i] = v  // sem hold nem suavizacao temporal
            else if (v >= old) { raw[i] = v; root.hold[i] = 3 }
            else if ((root.hold[i] || 0) > 0) { root.hold[i]--; raw[i] = old * 0.996 }
            else raw[i] = old + (v - old) * release
            if (raw[i] > peakBand) peakBand = raw[i]
            const bp = root.barPeak[i] || 0
            root.barPeak[i] = honest ? raw[i]
                : raw[i] >= bp ? raw[i] : bp * 0.995
        }
        // ping-pong: nunca escreve no array que e o quadro anterior
        if (root.bufA.length !== n) root.bufA = new Array(n)
        if (root.bufB.length !== n) root.bufB = new Array(n)
        const sm = prev === root.bufA ? root.bufB : root.bufA
        const quarter = Math.floor(n / 4)
        for (let i = 0; i < n; i++) {
            // desfoque das bandas graves e maquiagem do visual
            // aprovado; honesto mostra a banda como ela e.
            // Indices clampados inline: a closure g por banda
            // alocava 128 funcoes por quadro.
            sm[i] = !honest && i < quarter
                ? (raw[Math.max(0, i-2)] + 2*raw[Math.max(0, i-1)]
                    + 3*raw[i] + 2*raw[Math.min(n-1, i+1)]
                    + raw[Math.min(n-1, i+2)]) / 9 : raw[i]
        }
        root.spectrum = sm
        // Niveis uma vez por quadro + maior mudanca vs quadro
        // anterior: quadro identico (silencio assentado) nao pinta.
        if (root.levels.length !== n) root.levels = new Array(n)
        const lv = root.levels
        let maxDelta = 0, dirtyTop = 0
        const linear = root.lvlLinear, range = root.lvlRange
        for (let i = 0; i < n; i++) {
            const v = sm[i]
            const nl = linear ? Math.max(0, Math.min(1, v / 100))
                : Math.max(0, Math.min(1,
                    (20*Math.log10(Math.max(v, 0.001)/100) + range) / range))
            const old = lv[i] || 0
            const d = Math.abs(nl - old)
            if (d > maxDelta) maxDelta = d
            if (d > 0.0015) dirtyTop = Math.max(dirtyTop, nl, old)
            lv[i] = nl
        }
        root.dirtyTop = dirtyTop
        // bandMax so serve ao status IPC: nao calcular todo quadro
        if (root.statsWanted)
            for (let i = 0; i < n; i++)
                root.bandMax[i] = Math.max(root.bandMax[i] || 0, lv[i])
        if (root.frameCount % 30 === 0) root.energy = peakBand  // sem consumidor por quadro
        // Silencio de verdade: pico cru do cava no piso. Antes o
        // AGC amplificava o ruido de fundo, peakBand ficava > 1
        // para sempre, awake nunca dormia e a capsula pintava
        // 60 FPS de retangulo preto (auditoria itens 2 e 19).
        const quiet = srcPeak <= 3
        root.quietFrames = quiet ? root.quietFrames + 1 : 0
        if (root.style === "espectrograma" && !quiet) {
            const h = root.specHist.slice(-89)
            h.push(lv.slice()); root.specHist = h
        }
        if (!quiet) {
            if (!root.awake) root.awake = true
            // restart a 60 Hz era wakeup de timer por quadro;
            // 1x/s basta para um timeout de 2,5 s.
            if (root.frameCount % Math.max(1, root.fps) === 0)
                sleepTimer.restart()
            if (Config.analyzerAgc && !honest) {
                const desired = Math.max(0.5, Math.min(4, 95 / Math.max(peakBand / root.agc, 1)))
                root.agc += (desired - root.agc) * (desired < root.agc ? 0.15 : 0.02)
            } else if (!Config.analyzerAgc) root.agc = 1
        } else if (root.quietFrames > 90) {
            root.awake = false  // ~1,5 s de piso: dorme sem esperar timer
        }
        if (root.visible && root.awake && !root.minimalFallback
                && (maxDelta > 0.0015 || root.style === "espectrograma")) {
            if (root.style === "espectro" && canvas.available
                    && root.dirtyTop > 0) {
                // Repinta so da faixa do topo que mudou ate a base;
                // acima disso a imagem anterior continua valida.
                const base = canvas.height - 3
                const y = Math.max(0, base
                    - Math.max(root.dirtyTop, root.honest ? 0 : 0.09)
                        * 0.99 * (canvas.height - 6) - 2)
                canvas.markDirty(Qt.rect(0, y, canvas.width,
                    canvas.height - y))
            } else canvas.requestPaint()
        }
    }
    Timer { interval: Math.round(1000 / root.fps); repeat: true; running: Config.analyzerDemo
        property real t: 0
        onTriggered: {
            t += 0.016
            const beat = Math.pow(Math.max(0, Math.sin(t * 4.2)), 3)
            const parts = []
            for (let i = 0; i < root.bands; i++) {
                const bass = 95 * beat * Math.exp(-i / 14)
                const mid = 42 * Math.exp(-Math.pow(i - 42 - 12*Math.sin(t*0.9), 2) / 180)
                const high = 26 * Math.exp(-(root.bands - 1 - i) / 20) * (0.6 + 0.4*Math.sin(t*13 + i))
                parts.push(Math.max(1, bass + mid + high + Math.random() * 9))
            }
            root.feedSpectrum(parts)
            root.lufs = -9 - 3 * (1 - beat); root.shown = root.lufs
            root.peak = Math.max(root.peak * 0.999, root.lufs)
            root.tp = -1.2 + beat; root.corr = 0.72 + 0.2*Math.sin(t)
            root.peakL = -3 + 2*beat; root.peakR = -4 + 2*beat
            root.rms = -12 + 3*beat
            const h = root.waveHist.slice(-119)
            h.push({l: 0.25 + 0.7*beat, r: 0.2 + 0.65*beat}); root.waveHist = h
            const wl = []
            for (let i = 0; i < 48; i++) wl.push(Math.sin(i/4 + t*9) * (0.3+0.7*beat))
            root.waveLine = wl
            root.awake = true
            canvas.requestPaint()
        } }
    function lvlOf(v) {
        if (root.lvlLinear)
            return Math.max(0, Math.min(1, v / 100))
        return Math.max(0, Math.min(1,
            (20*Math.log10(Math.max(v,0.001)/100)+root.lvlRange)/root.lvlRange))
    }
    readonly property var cmapStops: Config.analyzerColorMode === "tema"
        ? [[0,Theme.secondary.toString()],[0.5,Theme.primary.toString()],[1,Theme.tertiary.toString()]]
        : Config.analyzerColorMode === "custom"
        ? [[0,Config.analyzerColors.low],[0.5,Config.analyzerColors.mid],[1,Config.analyzerColors.high]]
        : [[0,"#00e68a"],[0.25,"#00d5ff"],[0.45,"#1e3cff"],[0.62,"#6a00ff"],[0.78,"#ff00c8"],[0.9,"#ff1a1a"],[1,"#ff5a00"]]
    // LUT de 256 cores: parse de hex uma vez, nao por coluna/frame
    readonly property var cmapLut: {
        const rgb = h => [parseInt(h.slice(1,3),16),parseInt(h.slice(3,5),16),parseInt(h.slice(5,7),16)]
        const out = []
        for (let i = 0; i < 256; i++) {
            const t = i / 255
            for (let k = 1; k < cmapStops.length; k++) if (t <= cmapStops[k][0]) {
                const a = cmapStops[k-1], b = cmapStops[k], f = (t-a[0])/(b[0]-a[0])
                const ca = rgb(a[1]), cb = rgb(b[1])
                out.push(Qt.rgba((ca[0]+(cb[0]-ca[0])*f)/255,
                        (ca[1]+(cb[1]-ca[1])*f)/255,
                        (ca[2]+(cb[2]-ca[2])*f)/255, 1))
                break
            }
            if (out.length === i) { const c = rgb(cmapStops[cmapStops.length-1][1])
                out.push(Qt.rgba(c[0]/255, c[1]/255, c[2]/255, 1)) }
        }
        return out
    }
    function cmap(t) {
        return cmapLut[Math.max(0, Math.min(255, Math.round(t * 255)))]
    }
    Row {
        id: surface
        anchors.centerIn: parent
        spacing: 8
        // Modulos laterais nao somem no silencio; quem dorme e so
        // o canvas, substituido pela linha de silencio (item 19).
        // Superficie entra/sai com fade+escala (ligar/desligar e
        // fullscreen, junto com a barra); antes era pop seco.
        // Minimalista: exitScale 1, so fade. Desligada: 0.
        opacity: root.surfaceShown ? 1 : 0
        scale: root.surfaceShown ? 1 : Motion.exitScale
        Behavior on opacity { NumberAnimation {
            duration: root.surfaceShown ? Motion.enter : Motion.exit
            easing.type: root.surfaceShown ? Motion.easeOut
                : Motion.easeExit } }
        Behavior on scale { NumberAnimation {
            duration: root.surfaceShown ? Motion.enter : Motion.exit
            easing.type: root.surfaceShown ? Motion.easeReveal
                : Motion.easeExit
            easing.overshoot: root.surfaceShown ? Motion.overshoot : 0 } }
        Repeater { model: Config.analyzerModules("left")
            Loader { required property string modelData
                sourceComponent: moduleComp; property string mod: modelData } }
        Item {
            visible: !root.minimal || root.minimalFallback
            width: root.centerW; height: Config.barCapsuleHeight()
            Rectangle { anchors.fill: parent; radius: Math.min(Config.barOpt("radius"), height/2)
                // fundo proprio so em capsulas/ilhas; nos outros estilos
                // a faixa/pilula da barra ja esta atras
                // fundo preto #030308 do aprovado (configuravel)
                color: root.effectiveBackground === "transparente" ? "transparent"
                    : root.effectiveBackground === "tema"
                    ? ((Config.barStyle === "capsulas" || Config.barStyle === "ilhas")
                        ? Theme.capsuleColor : "transparent")
                    : "#030308"
                opacity: Config.analyzerBgOpacity / 100 }
            Text { anchors.centerIn: parent; visible: root.minimalFallback
                text: "LUFS " + root.lufs.toFixed(0) + "  ·  TP " + root.tp.toFixed(1)
                color: root.effectiveBackground === "preto" ? "#f1dedd" : Theme.textColor
                font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
                font.pixelSize: 13; font.bold: true }
            // Estado de silencio desenhado: linha fina no centro da
            // capsula, sem fingir medicao (item 19). Encolher a
            // capsula exigiria mexer na largura em Config/Bar.
            Rectangle { anchors.centerIn: parent
                width: parent.width * 0.55; height: 2; radius: 1
                color: root.markerColor
                // Cruza com o canvas: aparece no slow do sono, some
                // no content do despertar (antes pop seco sobre o
                // canvas ainda desvanecendo).
                visible: opacity > 0.01
                opacity: !root.awake && !root.minimal
                    && !Config.analyzerDemo ? 0.28 : 0
                Behavior on opacity { NumberAnimation {
                    duration: root.awake ? Motion.content : Motion.slow
                    easing.type: Motion.easeOut } } }
            Canvas {
                id: canvas; anchors.fill: parent; visible: !root.minimalFallback
                opacity: root.awake || Config.analyzerDemo ? 1 : 0
                // Acordar e resposta (content); dormir e despedida
                // (slow). Antes os dois slow: a musica comecava e o
                // espectro levava 420ms pra aparecer no suave.
                Behavior on opacity { NumberAnimation {
                    duration: root.awake || Config.analyzerDemo
                        ? Motion.content : Motion.slow
                    easing.type: Motion.easeOut } }
                renderStrategy: Canvas.Threaded
                onPaint: {
                    const ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
                    const spec = root.spectrum
                    ctx.save()
                    ctx.beginPath()
                    const cr = 21
                    ctx.moveTo(2+cr, 2); ctx.lineTo(width-2-cr, 2)
                    ctx.arc(width-2-cr, 2+cr, cr, -Math.PI/2, 0)
                    ctx.lineTo(width-2, height-2-cr)
                    ctx.arc(width-2-cr, height-2-cr, cr, 0, Math.PI/2)
                    ctx.lineTo(2+cr, height-2)
                    ctx.arc(2+cr, height-2-cr, cr, Math.PI/2, Math.PI)
                    ctx.lineTo(2, 2+cr)
                    ctx.arc(2+cr, 2+cr, cr, Math.PI, Math.PI*1.5)
                    ctx.closePath(); ctx.clip()
                    if (root.style === "waveform") paintWaveform(ctx)
                    else if (root.style === "linha") paintLine(ctx)
                    else if (root.style === "espectrograma") paintSpectrogram(ctx)
                    else if (spec && spec.length >= root.bands) {
                        if (root.style === "barras") paintBars(ctx, spec)
                        else if (root.style === "espelhado") paintMirrored(ctx, spec)
                        else if (root.style === "pontos") paintDots(ctx, spec)
                        else if (root.style === "fft") paintFft(ctx, spec)
                        else if (root.style === "ondas") paintWaves(ctx, spec)
                        else if (root.style === "circular") paintCircular(ctx, spec)
                        else paintSpectrum(ctx, spec)
                    }
                    ctx.restore()
                }
                // Agrega TODAS as bandas no bucket (max), sem pular
                // bandas como a amostragem j=floor(i*len/n) fazia.
                function bucket(arr, i, n) {
                    const lo = Math.floor(i * arr.length / n)
                    const hi = Math.max(lo + 1, Math.ceil((i + 1) * arr.length / n))
                    let m = 0
                    for (let j = lo; j < hi && j < arr.length; j++)
                        m = Math.max(m, arr[j] || 0)
                    return m
                }
                function paintSpectrum(ctx, spec) {
                    // Visual aprovado intacto (montanha solida, cor
                    // por volume); custo cortado: x em cache, y em
                    // buffer reusado, sem closure por segmento, cor
                    // como objeto (sem parse CSS) quantizada em 128
                    // passos para agrupar mais fills consecutivos.
                    const insetY = 3, bandX = 5
                    const base = height - insetY, maxH = height - 2*insetY
                    const lv = root.levels, n = spec.length
                    const floor = root.honest ? 0 : 0.09
                    const xkey = width + "|" + n
                    if (root.specXsKey !== xkey) {
                        root.specXsKey = xkey
                        const xs = new Array(n + 2)
                        const stepX = (width - 2*bandX) / (n - 1)
                        xs[0] = 0
                        for (let i = 0; i < n; i++) xs[i+1] = bandX + i*stepX
                        xs[n+1] = width
                        root.specXs = xs
                    }
                    if (root.specYs.length !== n + 2)
                        root.specYs = new Array(n + 2)
                    const xs = root.specXs, ys = root.specYs
                    for (let i = 0; i < n; i++)
                        ys[i+1] = base - Math.max(lv[i] || 0, floor) * 0.99 * maxH
                    ys[0] = ys[1]; ys[n+1] = ys[n]
                    const lut = root.cmapLut
                    let curIdx = -1
                    for (let i = 0; i < n + 1; i++) {
                        const a = lv[Math.max(0, i-1)] || 0
                        const b = lv[Math.min(n-1, i)] || 0
                        const idx = Math.min(127,
                            Math.round((a + b) * 63.5)) * 2
                        if (idx !== curIdx) {
                            if (curIdx >= 0) ctx.fill()
                            ctx.beginPath(); ctx.fillStyle = lut[idx]
                            curIdx = idx
                        }
                        ctx.moveTo(xs[i], base); ctx.lineTo(xs[i], ys[i])
                        ctx.lineTo(xs[i+1], ys[i+1]); ctx.lineTo(xs[i+1], base)
                        ctx.closePath()
                    }
                    if (curIdx >= 0) ctx.fill()
                }
                function paintBars(ctx, spec) {
                    const n = Math.min(64, spec.length), bw = (width - 24) / n
                    for (let i = 0; i < n; i++) {
                        const v = bucket(root.levels, i, n)
                        const h = Math.max(v, root.honest ? 0 : 0.04) * (height - 8)
                        const x = 12 + i*bw
                        ctx.fillStyle = root.cmap(v)
                        ctx.fillRect(x + 1, height - 4 - h, bw - 2, h)
                        if (Config.analyzerPeakHold && !root.honest) {
                            const pk = root.lvlOf(bucket(root.barPeak, i, n)) * (height - 8)
                            ctx.fillStyle = root.markerColor
                            ctx.fillRect(x + 1, height - 6 - pk, bw - 2, 2)
                        }
                    }
                }
                function paintCircular(ctx, spec) {
                    const cx = width/2, cy = height/2
                    const n = 64
                    for (let i = 0; i < n; i++) {
                        const v = bucket(root.levels, i, n)
                        const ang = i/n * Math.PI * 2 - Math.PI/2
                        const rx0 = width * 0.30, ry0 = 7
                        const rx1 = rx0 + v * width * 0.16, ry1 = ry0 + v * 9
                        ctx.strokeStyle = root.cmap(v); ctx.lineWidth = 2.6
                        ctx.beginPath()
                        ctx.moveTo(cx + Math.cos(ang)*rx0, cy + Math.sin(ang)*ry0)
                        ctx.lineTo(cx + Math.cos(ang)*rx1, cy + Math.sin(ang)*ry1)
                        ctx.stroke()
                    }
                    ctx.fillStyle = root.markerColor
                    ctx.beginPath(); ctx.arc(cx, cy, 2.4, 0, Math.PI*2); ctx.fill()
                }
                function paintFft(ctx, spec) {
                    const base = height - 3, maxH = height - 6
                    ctx.beginPath()
                    for (let i = 0; i < spec.length; i++) {
                        const x = 5 + i*(width-10)/(spec.length-1)
                        const y = base - Math.max(root.levels[i]||0, root.honest ? 0 : 0.03)*maxH
                        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                    }
                    ctx.strokeStyle = root.accent; ctx.lineWidth = 1.8; ctx.stroke()
                    ctx.lineTo(width-5, base); ctx.lineTo(5, base); ctx.closePath()
                    ctx.globalAlpha = 0.28; ctx.fillStyle = root.accent; ctx.fill()
                    ctx.globalAlpha = 1
                }
                function paintMirrored(ctx, spec) {
                    const n = Math.min(64, spec.length), bw = (width - 24) / n
                    const mid = height / 2
                    for (let i = 0; i < n; i++) {
                        const v = bucket(root.levels, i, n)
                        const h = Math.max(v, root.honest ? 0 : 0.04) * (mid - 4)
                        ctx.fillStyle = root.cmap(v)
                        ctx.fillRect(12 + i*bw + 1, mid - h, bw - 2, h * 2)
                        if (Config.analyzerPeakHold && !root.honest) {
                            const pk = root.lvlOf(bucket(root.barPeak, i, n)) * (mid - 4)
                            ctx.fillStyle = root.markerColor
                            ctx.fillRect(12 + i*bw + 1, mid - pk - 2, bw - 2, 2)
                            ctx.fillRect(12 + i*bw + 1, mid + pk, bw - 2, 2)
                        }
                    }
                }
                function paintDots(ctx, spec) {
                    const n = Math.min(48, spec.length), rows = 8
                    const cw = (width - 24) / n, ch = (height - 10) / rows
                    for (let i = 0; i < n; i++) {
                        const v = bucket(root.levels, i, n)
                        const lit = root.honest ? Math.round(v * rows)
                        : v > 0.02 ? Math.max(1, Math.round(v * rows)) : 0
                        for (let r2 = 0; r2 < rows; r2++) {
                            const on = r2 < lit
                            ctx.fillStyle = on ? root.cmap((r2 + 1) / rows) : "rgba(255,255,255,0.16)"
                            ctx.beginPath()
                            ctx.arc(12 + i*cw + cw/2, height - 5 - r2*ch - ch/2,
                                Math.min(cw * 0.38, ch * 0.48), 0, Math.PI*2)
                            ctx.fill()
                        }
                    }
                }
                function paintWaves(ctx, spec) {
                    const base = height - 3, maxH = height - 6
                    const pts = []
                    for (let i = 0; i < spec.length; i++)
                        pts.push([5 + i*(width-10)/(spec.length-1),
                            base - Math.max(root.levels[i]||0, root.honest ? 0 : 0.05)*maxH])
                    ctx.beginPath(); ctx.moveTo(pts[0][0], base)
                    ctx.lineTo(pts[0][0], pts[0][1])
                    for (let i = 1; i < pts.length - 1; i++) {
                        const mx = (pts[i][0] + pts[i+1][0]) / 2
                        const my = (pts[i][1] + pts[i+1][1]) / 2
                        ctx.quadraticCurveTo(pts[i][0], pts[i][1], mx, my)
                    }
                    ctx.lineTo(width-5, base); ctx.closePath()
                    const grad = ctx.createLinearGradient(0, 0, 0, height)
                    grad.addColorStop(0, String(root.cmap(0.95)))
                    grad.addColorStop(0.55, String(root.cmap(0.55)))
                    grad.addColorStop(1, String(root.cmap(0.08)))
                    ctx.fillStyle = grad; ctx.fill()
                }
                function paintSpectrogram(ctx) {
                    const h = root.specHist
                    if (h.length < 2) return
                    const cols = 90, cw = (width - 16) / cols
                    const rows = 24, ch = (height - 8) / rows
                    // 90x24 celulas: agrupar por cor da LUT (alfa
                    // quantizado em 32 passos fora do modo honesto)
                    // em vez de 2160 fillStyle/fillRect soltos.
                    const groups = {}
                    for (let c = 0; c < h.length; c++) {
                        const col = h[c], x = 8 + (cols - h.length + c) * cw
                        for (let r2 = 0; r2 < rows; r2++) {
                            const v = bucket(col, r2, rows)
                            const key = Math.round(v * 255) + "|"
                                + (root.honest ? Math.round(v * 255)
                                               : Math.round(v * 31))
                            if (!groups[key]) groups[key] = []
                            groups[key].push([x, height - 4 - (r2+1)*ch, v])
                        }
                    }
                    for (const key in groups) {
                        const cells = groups[key]
                        ctx.globalAlpha = root.honest ? cells[0][2]
                            : 0.06 + 0.94 * (Math.round(cells[0][2] * 31) / 31)
                        ctx.fillStyle = root.cmap(cells[0][2])
                        ctx.beginPath()
                        for (let k = 0; k < cells.length; k++)
                            ctx.rect(cells[k][0], cells[k][1], cw + 0.5, ch + 0.5)
                        ctx.fill()
                    }
                    ctx.globalAlpha = 1
                }
                function paintWaveform(ctx) {
                    const h = root.waveHist, mid = height/2
                    if (h.length < 2) return
                    const step = (width - 20) / 119
                    for (let i = 0; i < h.length; i++) {
                        const x = 10 + i*step, c = h[i]
                        ctx.strokeStyle = root.cmap(Math.min(1, Math.max(c.l, c.r)))
                        ctx.lineWidth = Math.max(1.4, step - 0.8)
                        ctx.beginPath()
                        ctx.moveTo(x, mid - c.l*(mid-3))
                        ctx.lineTo(x, mid + c.r*(mid-3))
                        ctx.stroke()
                    }
                }
                function paintLine(ctx) {
                    const wl = root.waveLine, mid = height/2
                    ctx.strokeStyle = root.accent; ctx.lineWidth = 2
                    ctx.shadowColor = root.accent; ctx.shadowBlur = 6
                    ctx.beginPath()
                    const n = Math.max(wl.length, 2)
                    for (let i = 0; i < n; i++) {
                        const x = 8 + i/(n-1)*(width-16)
                        const v = Math.max(-1, Math.min(1, (wl[i] || 0) * 1.8))
                        const y = mid - v*(mid-4)
                        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                    }
                    ctx.stroke(); ctx.shadowBlur = 0
                }
            }
        }
        Repeater { model: Config.analyzerModules("right")
            Loader { required property string modelData
                sourceComponent: moduleComp; property string mod: modelData } }
    }
    Component {
        id: moduleComp
        Item {
            width: Config.analyzerModuleWidth(mod); height: Config.barCapsuleHeight()
            Rectangle { anchors.fill: parent; radius: Math.min(Config.barOpt("radius"), height/2)
                // fundo proprio so em capsulas/ilhas; nos outros estilos
                // a faixa/pilula da barra ja esta atras
                color: (Config.barStyle === "capsulas" || Config.barStyle === "ilhas")
                    ? Theme.capsuleColor : "transparent" }
            Item { anchors.fill: parent; visible: mod === "tp"
                Text { anchors.centerIn: parent; text: root.tp.toFixed(1)
                    color: root.meterStatus !== "ok" || root.tp > -1 ? "#ff3b30" : Theme.textColor
                    font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 16; font.bold: true; font.features: ({ "tnum": 1 }) }
                Text { anchors.left: parent.horizontalCenter; anchors.leftMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "TP"; color: root.accent; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
                    font.pixelSize: 8; font.bold: true } }
            Item { anchors.fill: parent; visible: mod === "lufs"
                Column { anchors.left: parent.left; anchors.leftMargin: 12
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 4; spacing: 0.8
                    Repeater { model: 15
                        Rectangle { width: 13; height: 1.4
                            readonly property real lvl: -3 - index * 1.9
                            color: root.shown >= lvl
                                ? (lvl > -9 ? "#ff3b30" : lvl > -18 ? "#ffd60a" : "#30d158")
                                : Design.trackBg } } }
                Rectangle { anchors.left: parent.left; anchors.leftMargin: 11
                    width: 8; height: 2; radius: 1; color: Theme.textColor
                    y: parent.height - 4 - Math.max(2, Math.min(38, (root.peak+30)/30*38)) }
                Text { anchors.right: parent.right; anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.lufs.toFixed(0); color: Theme.textColor
                    font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 13; font.bold: true; font.features: ({ "tnum": 1 }) } }
            Item { anchors.fill: parent; visible: mod === "lufs-i"
                Column { anchors.centerIn: parent; spacing: 1
                    Text { anchors.horizontalCenter: parent.horizontalCenter
                        text: "I " + root.lufsI.toFixed(1)
                        color: root.meterStatus === "ok" ? Theme.textColor : "#ff3b30"
                        font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 13; font.bold: true; font.features: ({ "tnum": 1 }) }
                    Text { anchors.horizontalCenter: parent.horizontalCenter
                        text: "LRA " + root.lra.toFixed(1)
                        color: Theme.textVariant
                        font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 10; font.features: ({ "tnum": 1 }) } } }
            Item { anchors.fill: parent; visible: mod === "lufs-m"
                Column { anchors.centerIn: parent; spacing: 1
                    Text { anchors.horizontalCenter: parent.horizontalCenter
                        text: "M " + root.lufsM.toFixed(1)
                        color: root.meterStatus === "ok" ? Theme.textColor : "#ff3b30"
                        font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 13; font.bold: true; font.features: ({ "tnum": 1 }) }
                    Text { anchors.horizontalCenter: parent.horizontalCenter
                        text: "S " + root.lufs.toFixed(1)
                        color: Theme.textVariant
                        font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 10; font.features: ({ "tnum": 1 }) } } }
            Item { anchors.fill: parent; visible: mod === "correlacao"
                Text { anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top; anchors.topMargin: 5
                    text: root.corr.toFixed(2); color: root.corr < 0 ? "#ff3b30" : Theme.textColor
                    font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 13; font.bold: true; font.features: ({ "tnum": 1 }) }
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 9
                    width: 56; height: 4; radius: 2; color: Design.trackBg
                    Rectangle { width: 2; height: 8; y: -2; color: Theme.textVariant
                        x: parent.width/2 - 1 }
                    Rectangle { width: 6; height: 6; radius: 3; y: -1
                        color: root.corr < 0 ? "#ff3b30" : "#30d158"
                        x: (root.corr + 1)/2 * (parent.width - 6) } }
                Text { anchors.right: parent.right; anchors.rightMargin: 7
                    anchors.top: parent.top; anchors.topMargin: 7
                    text: "φ"; color: root.accent; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 9 } }
            Item { anchors.fill: parent; visible: mod === "pico-lr"
                Column { anchors.centerIn: parent; spacing: 3
                    Repeater { model: [root.peakL, root.peakR]
                        Row { required property real modelData
                            required property int index; spacing: 4
                            Text { text: index === 0 ? I18n.tr("L") : I18n.tr("R"); color: Theme.textVariant
                                font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 9; font.bold: true }
                            Rectangle { width: 34; height: 5; radius: 2; color: Design.trackBg
                                anchors.verticalCenter: parent.verticalCenter
                                Rectangle { height: parent.height; radius: 2
                                    width: Math.max(0, Math.min(1, (modelData+40)/40)) * parent.width
                                    color: modelData > -3 ? "#ff3b30"
                                         : modelData > -12 ? "#ffd60a" : "#30d158" } } } } } }
            Item { anchors.fill: parent; visible: mod === "rms"
                Text { anchors.centerIn: parent; text: root.rms.toFixed(0)
                    color: Theme.textColor; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 15; font.bold: true; font.features: ({ "tnum": 1 }) }
                Text { anchors.left: parent.horizontalCenter; anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "RMS"; color: root.accent; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
                    font.pixelSize: 7; font.bold: true } }
            Item { anchors.fill: parent; visible: mod === "faixa"
                Text { anchors.centerIn: parent; width: parent.width - 28
                    horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: root.player ? (root.player.trackTitle || "—") : I18n.tr("nada tocando")
                    color: Theme.textColor; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 12 } }
            Canvas { id: miniCanvas; anchors.fill: parent; visible: mod === "mini"
                renderStrategy: Canvas.Threaded
                Connections { target: root
                    function onFrameCountChanged() {
                        if (miniCanvas.visible && root.awake)
                            miniCanvas.requestPaint() } }
                onPaint: {
                    const ctx = getContext("2d"); ctx.clearRect(0,0,width,height)
                    const spec = root.levels
                    if (!spec || spec.length < 16) return
                    const n = 32, bw = (width-20)/n
                    for (let i = 0; i < n; i++) {
                        const lo = Math.floor(i * spec.length / n)
                        const hi = Math.max(lo + 1, Math.ceil((i + 1) * spec.length / n))
                        let v = 0
                        for (let j = lo; j < hi && j < spec.length; j++)
                            v = Math.max(v, spec[j] || 0)
                        ctx.fillStyle = root.cmap(v)
                        const hv = Math.max(v, root.honest ? 0 : 0.05)
                        ctx.fillRect(10 + i*bw + 0.5, height-5-hv*(height-10),
                            bw-1, hv*(height-10))
                    }
                } }
        }
    }
    Rectangle { anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top; anchors.topMargin: 2
        width: hoverText.implicitWidth + 14; height: 16; radius: 8; color: "#cc030308"
        visible: opacity > 0.01
        opacity: root.hoverLabel !== "" ? 1 : 0
        scale: root.hoverLabel !== "" ? 1 : Motion.exitScale
        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        Text { id: hoverText; anchors.centerIn: parent; text: root.hoverShown
            color: "#ffffff"; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 10; font.bold: true } }
    MouseArea { anchors.fill: parent; hoverEnabled: true
        enabled: root.surfaceShown
        onExited: root.hoverLabel = ""
        onPositionChanged: mouse => {
            if (["waveform","linha","minimalista"].includes(root.style))
                { root.hoverLabel = ""; return }
            const cx0 = (root.width - root.centerW)/2 + 5
            const cx1 = (root.width + root.centerW)/2 - 5
            if (mouse.x < cx0 || mouse.x > cx1) { root.hoverLabel = ""; return }
            const t = (mouse.x - cx0) / (cx1 - cx0)
            const f = Config.analyzerLowFreq * Math.pow(Config.analyzerHighFreq / Config.analyzerLowFreq, t)
            const notes = ["C","C#","D","D#","E","F","F#","G","G#","A","A#","B"]
            const midi = Math.round(69 + 12 * Math.log2(f / 440))
            const note = notes[((midi % 12) + 12) % 12] + (Math.floor(midi / 12) - 1)
            root.hoverLabel = (f < 1000 ? Math.round(f) + " Hz"
                : (f/1000).toFixed(2) + " kHz") + "  " + note
        }
        onClicked: root.tapped() }
}
