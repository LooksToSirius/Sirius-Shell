.pragma library
// Modelo puro do layout da barra. O analisador NAO entra: ele e a
// identidade central da Sirius, nao um widget comum rearranjavel.
// Esquerda e direita sao zonas; dentro da direita as ilhas
// semanticas (midia/status/alerta/relogio) continuam agrupando,
// a ordem decide a posicao dentro de cada ilha e a leitura geral.
var LEFT_DEFAULT = ["logo", "workspaces", "system"]
var RIGHT_DEFAULT = ["media", "recording", "tray", "privacy",
    "network", "bluetooth", "audio", "clipboard", "battery",
    "notifications", "clock", "caffeine", "session"]
var LOCKED = ["analyzer"]
function defaults() {
    return { left: LEFT_DEFAULT.slice(), right: RIGHT_DEFAULT.slice() }
}
function clean(list, allowed, seen) {
    var out = []
    if (!Array.isArray(list)) return out
    for (var i = 0; i < list.length; i++) {
        var id = list[i]
        if (allowed.indexOf(id) >= 0 && !seen[id]) {
            seen[id] = true; out.push(id)
        }
    }
    return out
}
// Normaliza qualquer entrada: settings novo (barLayout), antigo
// (widgetOrder so da direita) ou lixo editado a mao. Widget novo
// entra na posicao padrao; desconhecido e duplicado saem; nenhum
// widget conhecido some.
function normalize(layout, legacyOrder) {
    var seen = {}
    var left = clean(layout && layout.left, LEFT_DEFAULT, seen)
    var rightSource = layout && Array.isArray(layout.right)
        ? layout.right : legacyOrder
    var right = clean(rightSource, RIGHT_DEFAULT, seen)
    LEFT_DEFAULT.forEach(function (id, i) {
        if (!seen[id]) { left.splice(Math.min(i, left.length), 0, id); seen[id] = true }
    })
    RIGHT_DEFAULT.forEach(function (id, i) {
        if (!seen[id]) { right.splice(Math.min(i, right.length), 0, id); seen[id] = true }
    })
    return { left: left, right: right }
}
function zoneOf(layout, id) {
    if (layout.left.indexOf(id) >= 0) return "left"
    if (layout.right.indexOf(id) >= 0) return "right"
    return ""
}
// Move dentro da zona. Indice clampado; id travado ou ausente nao
// mexe em nada. Retorna layout novo, nunca muta a entrada.
function move(layout, id, toIndex) {
    var next = normalize(layout)
    if (LOCKED.indexOf(id) >= 0) return next
    var zone = zoneOf(next, id)
    if (zone === "") return next
    var list = next[zone]
    var from = list.indexOf(id)
    list.splice(from, 1)
    var to = Math.max(0, Math.min(list.length, Math.round(toIndex)))
    list.splice(to, 0, id)
    return next
}
function moveBy(layout, id, dir) {
    var next = normalize(layout)
    var zone = zoneOf(next, id)
    if (zone === "") return next
    return move(next, id, next[zone].indexOf(id) + dir)
}
function same(a, b) {
    return JSON.stringify(normalize(a)) === JSON.stringify(normalize(b))
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = { LEFT_DEFAULT: LEFT_DEFAULT,
        RIGHT_DEFAULT: RIGHT_DEFAULT, LOCKED: LOCKED,
        defaults: defaults, normalize: normalize, zoneOf: zoneOf,
        move: move, moveBy: moveBy, same: same }
}
