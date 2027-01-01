.pragma library
// Geometria pura da morfose entre superficies. Sem estado e sem
// dependencia de Quickshell: o mesmo arquivo e exercitado em Node
// pelos testes e importado pelo QML.
function clamp01(v) { return Math.max(0, Math.min(1, v)) }
function smoothstep(v) {
    var t = clamp01(v)
    return t * t * (3 - 2 * t)
}
// Nascimento por limiar, identico ao Sirius Player: conteudo nao
// aparece com pop nem salto de derivada nas bordas da faixa.
function born(p, at, width) {
    return smoothstep((p - at) / (width || 0.22))
}
function lerp(a, b, t) { return a + (b - a) * t }
// Retangulo interpolado. t pode passar de 1 no overshoot de
// entrada (so a superficie respira); conteudo usa born() clampado.
function rect(from, to, t) {
    return {
        x: lerp(from.x, to.x, t),
        y: lerp(from.y, to.y, t),
        width: Math.max(1, lerp(from.width, to.width, t)),
        height: Math.max(1, lerp(from.height, to.height, t)),
        radius: Math.max(0, lerp(from.radius || 0, to.radius || 0, t))
    }
}
function validRect(r) {
    return !!r && isFinite(r.x) && isFinite(r.y)
        && isFinite(r.width) && isFinite(r.height)
        && r.width > 0 && r.height > 0
}
// Pares que morfoseiam: superficies ancoradas na barra, sem scrim
// de tela cheia. Overview/binds tem materia propria (scrim) e
// ficam para etapa seguinte especificada no README.
var PAIRS = {
    "panel": ["launcher", "powermenu", "notifications"],
    "launcher": ["panel", "powermenu", "notifications"],
    "powermenu": ["panel", "launcher", "notifications"],
    "notifications": ["panel", "launcher", "powermenu"]
}
function canMorph(from, to) {
    return from !== to && !!PAIRS[from] && PAIRS[from].indexOf(to) >= 0
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = { clamp01: clamp01, smoothstep: smoothstep,
        born: born, lerp: lerp, rect: rect, validRect: validRect,
        canMorph: canMorph, PAIRS: PAIRS }
}
