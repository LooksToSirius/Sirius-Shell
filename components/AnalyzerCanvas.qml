import QtQuick
import "../theme"
import "../config"

// Render compartilhado do analisador: MESMO desenho da barra e do
// player (estilo/cores/escala das opcoes no menu, Config.analyzer*).
// Nao abre processo: recebe levels/spectrum/wave do Analyzer
// (um cava, um meter). Repaint quem chama e o dono, gated visivel.
Canvas {
    id: root
    property var levels: []
    property var spectrum: []
    property var barPeak: []
    property var waveHist: []
    property var waveLine: []
    property var specHist: []
    property int bands: Math.max(16, Config.analyzerBands)
    readonly property string style: Config.analyzerStyle
    readonly property bool honest: Config.analyzerHonest
    readonly property color accent: Theme.primary
    property string markerColor: "#f1dedd"
    // Escala em relacao a capsula da barra: na barra unit=1 e o
    // desenho e o aprovado; no player o canvas e maior na MESMA
    // proporcao e toda constante em px escala junto -- mesmo
    // espectro, so maior, sem deformar.
    readonly property real unit: Math.max(0.1,
        height / Math.max(1, Config.barCapsuleHeight()))
    property var specXs: []
    property string specXsKey: ""
    property var specYs: []
    readonly property bool lvlLinear: Config.analyzerScale === "linear"
    readonly property real lvlRange: Config.analyzerScale === "db30" ? 30
        : Config.analyzerScale === "db60" ? 60 : 42
    function lvlOf(v) {
        if (root.lvlLinear) return Math.max(0, Math.min(1, v / 100))
        return Math.max(0, Math.min(1,
            (20*Math.log10(Math.max(v,0.001)/100)+root.lvlRange)/root.lvlRange))
    }
    readonly property var cmapStops: Config.analyzerColorMode === "tema"
        ? [[0,Theme.secondary.toString()],[0.5,Theme.primary.toString()],[1,Theme.tertiary.toString()]]
        : Config.analyzerColorMode === "custom"
        ? [[0,Config.analyzerColors.low],[0.5,Config.analyzerColors.mid],[1,Config.analyzerColors.high]]
        : [[0,"#00e68a"],[0.25,"#00d5ff"],[0.45,"#1e3cff"],[0.62,"#6a00ff"],[0.78,"#ff00c8"],[0.9,"#ff1a1a"],[1,"#ff5a00"]]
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
    // Alternar o switch repinta na hora (silencio nao gera quadro
    // novo e o tique velho ficava na tela).
    readonly property bool peakHold: Config.analyzerPeakHold
    onPeakHoldChanged: requestPaint()
    onStyleChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    renderStrategy: Canvas.Threaded
    // FBO: rasteriza na GPU em vez de software (QQuickContext2D
    // comia ~11% de um nucleo a 60 FPS na capsula de 350px).
    renderTarget: Canvas.FramebufferObject
    onPaint: {
        if (width <= 0 || height <= 0) return
        const ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
        const spec = root.spectrum
        ctx.save()
        ctx.beginPath()
        const u = root.unit, e = 2 * u
        const cr = Math.min(21 * u, height/2, width/2)
        ctx.moveTo(e+cr, e); ctx.lineTo(width-e-cr, e)
        ctx.arc(width-e-cr, e+cr, cr, -Math.PI/2, 0)
        ctx.lineTo(width-e, height-e-cr)
        ctx.arc(width-e-cr, height-e-cr, cr, 0, Math.PI/2)
        ctx.lineTo(e+cr, height-e)
        ctx.arc(e+cr, height-e-cr, cr, Math.PI/2, Math.PI)
        ctx.lineTo(e, e+cr)
        ctx.arc(e+cr, e+cr, cr, Math.PI, Math.PI*1.5)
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
        const insetY = 3 * root.unit, bandX = 5 * root.unit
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
        // Mesma area preenchida, menos geometria: segmentos
        // consecutivos da mesma cor viram um poligono so (topo
        // quebrado + base), em vez de 97 trapezios sobrepostos
        // com arestas internas para o rasterizador processar.
        let curIdx = -1, runStart = 0
        for (let i = 0; i < n + 1; i++) {
            const a = lv[Math.max(0, i-1)] || 0
            const b = lv[Math.min(n-1, i)] || 0
            const idx = Math.min(127,
                Math.round((a + b) * 63.5)) * 2
            if (idx === curIdx) continue
            if (curIdx >= 0) {
                ctx.beginPath(); ctx.fillStyle = lut[curIdx]
                ctx.moveTo(xs[runStart], base)
                for (let j = runStart; j <= i; j++)
                    ctx.lineTo(xs[j], ys[j])
                ctx.lineTo(xs[i], base); ctx.closePath(); ctx.fill()
            }
            curIdx = idx; runStart = i
        }
        if (curIdx >= 0) {
            ctx.beginPath(); ctx.fillStyle = lut[curIdx]
            ctx.moveTo(xs[runStart], base)
            for (let j = runStart; j <= n; j++)
                ctx.lineTo(xs[j], ys[j])
            ctx.lineTo(xs[n + 1], base); ctx.closePath(); ctx.fill()
        }
        paintPeakTicks(ctx, base, maxH, bandX, 0.99)
    }
    // Peak hold nos estilos de montanha/linha (o padrao e
    // espectro: sem isto o switch nao fazia nada nele). Tique
    // por banda na altura do pico segurado, cor do marcador.
    function paintPeakTicks(ctx, base, maxH, insetX, scale) {
        if (!root.peakHold || root.honest) return
        const n = root.barPeak.length
        if (n < 2) return
        const u = root.unit
        ctx.fillStyle = root.markerColor
        ctx.globalAlpha = 0.85
        const stepX = (width - 2*insetX) / (n - 1)
        for (let i = 0; i < n; i++) {
            const pk = root.lvlOf(root.barPeak[i] || 0)
            if (pk <= 0.01) continue
            ctx.fillRect(insetX + i*stepX - u,
                base - pk*(scale || 1)*maxH - u,
                2*u, 2*u)
        }
        ctx.globalAlpha = 1
    }
    function paintBars(ctx, spec) {
        const u = root.unit
        const n = Math.min(64, spec.length), bw = (width - 24*u) / n
        for (let i = 0; i < n; i++) {
            const v = bucket(root.levels, i, n)
            const h = Math.max(v, root.honest ? 0 : 0.04) * (height - 8*u)
            const x = 12*u + i*bw
            ctx.fillStyle = root.cmap(v)
            ctx.fillRect(x + u, height - 4*u - h, bw - 2*u, h)
            if (root.peakHold && !root.honest) {
                const pk = root.lvlOf(bucket(root.barPeak, i, n)) * (height - 8*u)
                ctx.fillStyle = root.markerColor
                ctx.fillRect(x + u, height - 6*u - pk, bw - 2*u, 2*u)
            }
        }
    }
    function paintCircular(ctx, spec) {
        const cx = width/2, cy = height/2
        const n = 64
        for (let i = 0; i < n; i++) {
            const v = bucket(root.levels, i, n)
            const ang = i/n * Math.PI * 2 - Math.PI/2
            const rx0 = width * 0.30, ry0 = 7 * root.unit
            const rx1 = rx0 + v * width * 0.16, ry1 = ry0 + v * 9 * root.unit
            ctx.strokeStyle = root.cmap(v); ctx.lineWidth = 2.6 * root.unit
            ctx.beginPath()
            ctx.moveTo(cx + Math.cos(ang)*rx0, cy + Math.sin(ang)*ry0)
            ctx.lineTo(cx + Math.cos(ang)*rx1, cy + Math.sin(ang)*ry1)
            ctx.stroke()
        }
        ctx.fillStyle = root.markerColor
        ctx.beginPath(); ctx.arc(cx, cy, 2.4 * root.unit, 0, Math.PI*2); ctx.fill()
    }
    function paintFft(ctx, spec) {
        const u = root.unit
        const base = height - 3*u, maxH = height - 6*u
        ctx.beginPath()
        for (let i = 0; i < spec.length; i++) {
            const x = 5*u + i*(width-10*u)/(spec.length-1)
            const y = base - Math.max(root.levels[i]||0, root.honest ? 0 : 0.03)*maxH
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
        }
        ctx.strokeStyle = root.accent; ctx.lineWidth = 1.8 * u; ctx.stroke()
        ctx.lineTo(width-5*u, base); ctx.lineTo(5*u, base); ctx.closePath()
        ctx.globalAlpha = 0.28; ctx.fillStyle = root.accent; ctx.fill()
        ctx.globalAlpha = 1
        paintPeakTicks(ctx, base, maxH, 5*u)
    }
    function paintMirrored(ctx, spec) {
        const u = root.unit
        const n = Math.min(64, spec.length), bw = (width - 24*u) / n
        const mid = height / 2
        for (let i = 0; i < n; i++) {
            const v = bucket(root.levels, i, n)
            const h = Math.max(v, root.honest ? 0 : 0.04) * (mid - 4*u)
            ctx.fillStyle = root.cmap(v)
            ctx.fillRect(12*u + i*bw + u, mid - h, bw - 2*u, h * 2)
            if (root.peakHold && !root.honest) {
                const pk = root.lvlOf(bucket(root.barPeak, i, n)) * (mid - 4*u)
                ctx.fillStyle = root.markerColor
                ctx.fillRect(12*u + i*bw + u, mid - pk - 2*u, bw - 2*u, 2*u)
                ctx.fillRect(12*u + i*bw + u, mid + pk, bw - 2*u, 2*u)
            }
        }
    }
    function paintDots(ctx, spec) {
        const n = Math.min(48, spec.length), rows = 8
        const u = root.unit
        const cw = (width - 24*u) / n, ch = (height - 10*u) / rows
        for (let i = 0; i < n; i++) {
            const v = bucket(root.levels, i, n)
            const lit = root.honest ? Math.round(v * rows)
            : v > 0.02 ? Math.max(1, Math.round(v * rows)) : 0
            for (let r2 = 0; r2 < rows; r2++) {
                const on = r2 < lit
                ctx.fillStyle = on ? root.cmap((r2 + 1) / rows) : "rgba(255,255,255,0.16)"
                ctx.beginPath()
                ctx.arc(12*u + i*cw + cw/2, height - 5*u - r2*ch - ch/2,
                    Math.min(cw * 0.38, ch * 0.48), 0, Math.PI*2)
                ctx.fill()
            }
        }
    }
    function paintWaves(ctx, spec) {
        const u = root.unit
        const base = height - 3*u, maxH = height - 6*u
        const pts = []
        for (let i = 0; i < spec.length; i++)
            pts.push([5*u + i*(width-10*u)/(spec.length-1),
                base - Math.max(root.levels[i]||0, root.honest ? 0 : 0.05)*maxH])
        ctx.beginPath(); ctx.moveTo(pts[0][0], base)
        ctx.lineTo(pts[0][0], pts[0][1])
        for (let i = 1; i < pts.length - 1; i++) {
            const mx = (pts[i][0] + pts[i+1][0]) / 2
            const my = (pts[i][1] + pts[i+1][1]) / 2
            ctx.quadraticCurveTo(pts[i][0], pts[i][1], mx, my)
        }
        ctx.lineTo(width-5*u, base); ctx.closePath()
        const grad = ctx.createLinearGradient(0, 0, 0, height)
        grad.addColorStop(0, String(root.cmap(0.95)))
        grad.addColorStop(0.55, String(root.cmap(0.55)))
        grad.addColorStop(1, String(root.cmap(0.08)))
        ctx.fillStyle = grad; ctx.fill()
        paintPeakTicks(ctx, base, maxH, 5*u)
    }
    function paintSpectrogram(ctx) {
        const h = root.specHist
        if (h.length < 2) return
        const u = root.unit
        const cols = 90, cw = (width - 16*u) / cols
        const rows = 24, ch = (height - 8*u) / rows
        // 90x24 celulas: agrupar por cor da LUT (alfa
        // quantizado em 32 passos fora do modo honesto)
        // em vez de 2160 fillStyle/fillRect soltos.
        const groups = {}
        for (let c = 0; c < h.length; c++) {
            const col = h[c], x = 8*u + (cols - h.length + c) * cw
            for (let r2 = 0; r2 < rows; r2++) {
                const v = bucket(col, r2, rows)
                const key = Math.round(v * 255) + "|"
                    + (root.honest ? Math.round(v * 255)
                                   : Math.round(v * 31))
                if (!groups[key]) groups[key] = []
                groups[key].push([x, height - 4*u - (r2+1)*ch, v])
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
        const u = root.unit
        const step = (width - 20*u) / 119
        for (let i = 0; i < h.length; i++) {
            const x = 10*u + i*step, c = h[i]
            ctx.strokeStyle = root.cmap(Math.min(1, Math.max(c.l, c.r)))
            ctx.lineWidth = Math.max(1.4*u, step - 0.8*u)
            ctx.beginPath()
            ctx.moveTo(x, mid - c.l*(mid-3*u))
            ctx.lineTo(x, mid + c.r*(mid-3*u))
            ctx.stroke()
        }
    }
    function paintLine(ctx) {
        const wl = root.waveLine, mid = height/2
        const u = root.unit
        ctx.strokeStyle = root.accent; ctx.lineWidth = 2 * u
        ctx.shadowColor = root.accent; ctx.shadowBlur = 6 * u
        ctx.beginPath()
        const n = Math.max(wl.length, 2)
        for (let i = 0; i < n; i++) {
            const x = 8*u + i/(n-1)*(width-16*u)
            const v = Math.max(-1, Math.min(1, (wl[i] || 0) * 1.8))
            const y = mid - v*(mid-4*u)
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
        }
        ctx.stroke(); ctx.shadowBlur = 0
    }
}
