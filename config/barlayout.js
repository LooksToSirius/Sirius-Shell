.pragma library
// Modelo puro do layout da barra (Lego): tres zonas (left, center,
// right), instancias com id proprio (clock, clock#2), duplicar,
// remover, espaçador, separador, texto livre e widget
// declarativo de texto/comando (sem plugin). O analisador NAO
// entra: ele e a identidade central da Sirius, travado no centro
// por decisao do autor; widgets da zona central flanqueiam ele.
//
// Formato v2: { v: 2, left: [entry], center: [entry], right: [entry] }
// entry = { id, type } (+ text no widget de texto, size no espacador).
// Formato antigo (listas de strings left/right, ou so widgetOrder)
// migra sem mudar nada visualmente: mesmos widgets, mesma ordem,
// id = type (a visibilidade gravada por nome continua valendo).
var LEFT_DEFAULT = ["logo", "workspaces", "system"]
var RIGHT_DEFAULT = ["media", "recording", "tray", "privacy",
    "network", "bluetooth", "audio", "clipboard", "battery",
    "notifications", "clock", "caffeine", "session"]
var TYPES = LEFT_DEFAULT.concat(RIGHT_DEFAULT)
    .concat(["spacer", "separator", "text", "command"])
var LOCKED = ["analyzer"]
var ZONES = ["left", "center", "right"]
// Teto de instancias: maquina fraca nao vira arvore de natal por
// acidente de edicao manual; o teto e alto pra quem quer montar.
var MAX_ENTRIES = 48
// Grupos semanticos que dividem uma ilha na direita (e onde quer
// que estejam lado a lado): midia | status | alerta | relogio.
var GROUPS = {
    media: "media",
    tray: "status", recording: "status", privacy: "status",
    network: "status", bluetooth: "status", audio: "status",
    clipboard: "status",
    battery: "alert", notifications: "alert",
    clock: "clock", caffeine: "clock", session: "clock"
}

function entry(type, id) {
    var e = { id: id || type, type: type }
    if (type === "spacer") e.size = 16
    if (type === "text") e.text = ""
    return e
}
function defaults() {
    return { v: 2,
        left: LEFT_DEFAULT.map(function (t) { return entry(t) }),
        center: [],
        right: RIGHT_DEFAULT.map(function (t) { return entry(t) }) }
}
function isV2(layout) {
    return !!layout && (layout.v >= 2 || Array.isArray(layout.center))
}
function freshId(type, used) {
    if (!used[type]) return type
    var n = 2
    while (used[type + "#" + n]) n++
    return type + "#" + n
}
// Limpa uma lista de entries: tipo desconhecido sai, id duplicado
// ou incoerente ganha id novo (a instancia fica), texto e tamanho
// sao clampados. Nunca muta a entrada.
function cleanEntries(list, allowed, used, regenerate) {
    var out = []
    if (!Array.isArray(list)) return out
    for (var i = 0; i < list.length; i++) {
        var raw = list[i]
        var type = typeof raw === "string" ? raw
            : (raw && typeof raw.type === "string" ? raw.type : "")
        if (allowed.indexOf(type) < 0) continue
        var id = raw && typeof raw.id === "string" ? raw.id : type
        if (id !== type && id.indexOf(type + "#") !== 0) id = type
        // Legado: duplicado na lista cai (era assim). V2: id
        // repetido e instancia de verdade, ganha id novo e fica.
        if (used[id]) {
            if (!regenerate) continue
            id = freshId(type, used)
        }
        used[id] = true
        var e = entry(type, id)
        if (type === "spacer") {
            var s = raw && typeof raw.size === "number" ? raw.size : 16
            e.size = Math.max(2, Math.min(96, Math.round(s)))
        }
        if (type === "text")
            e.text = raw && typeof raw.text === "string"
                ? raw.text.slice(0, 80) : ""
        out.push(e)
    }
    return out
}
// Normaliza qualquer entrada. Legado: widget que falta entra na
// posicao padrao (ninguem perde widget na migracao). V2: a escolha
// da pessoa vale, inclusive remover widget de vez; repor e pelo
// "adicionar widget" das configuracoes.
function normalize(layout, legacyOrder) {
    var used = {}
    if (isV2(layout)) {
        var out = { v: 2, left: [], center: [], right: [] }
        var total = 0
        for (var z = 0; z < ZONES.length; z++) {
            var cleaned = cleanEntries(layout[ZONES[z]], TYPES, used, true)
            out[ZONES[z]] = cleaned.slice(0,
                Math.max(0, MAX_ENTRIES - total))
            total += out[ZONES[z]].length
        }
        return out
    }
    var left = cleanEntries(layout && layout.left, LEFT_DEFAULT, used)
    var rightSource = layout && Array.isArray(layout.right)
        ? layout.right : legacyOrder
    var right = cleanEntries(rightSource, RIGHT_DEFAULT, used)
    LEFT_DEFAULT.forEach(function (t, i) {
        if (!used[t]) {
            left.splice(Math.min(i, left.length), 0, entry(t))
            used[t] = true
        }
    })
    RIGHT_DEFAULT.forEach(function (t, i) {
        if (!used[t]) {
            right.splice(Math.min(i, right.length), 0, entry(t))
            used[t] = true
        }
    })
    return { v: 2, left: left, center: [], right: right }
}
function zoneOf(layout, id) {
    for (var z = 0; z < ZONES.length; z++)
        for (var i = 0; i < layout[ZONES[z]].length; i++)
            if (layout[ZONES[z]][i].id === id) return ZONES[z]
    return ""
}
function find(layout, id) {
    var zone = zoneOf(layout, id)
    if (!zone) return null
    for (var i = 0; i < layout[zone].length; i++)
        if (layout[zone][i].id === id)
            return { zone: zone, index: i, entry: layout[zone][i] }
    return null
}
function clone(layout) {
    return JSON.parse(JSON.stringify(normalize(layout)))
}
// Move pra zona/indice dados (indice clampado, ja sem a instancia).
// Assinatura antiga move(layout, id, indice) segue valendo dentro
// da mesma zona. Id travado ou ausente nao mexe em nada.
function move(layout, id, toZone, toIndex) {
    var next = clone(layout)
    if (LOCKED.indexOf(id) >= 0) return next
    var at = find(next, id)
    if (!at) return next
    if (typeof toZone === "number") { toIndex = toZone; toZone = at.zone }
    if (ZONES.indexOf(toZone) < 0) toZone = at.zone
    var moved = next[at.zone].splice(at.index, 1)[0]
    var list = next[toZone]
    var to = toIndex === undefined ? list.length
        : Math.max(0, Math.min(list.length, Math.round(toIndex)))
    list.splice(to, 0, moved)
    return next
}
// Um passo pra cima/baixo na leitura esquerda->centro->direita:
// na borda da zona, cruza pra zona vizinha (fim ao subir, comeco
// ao descer). E o que o teclado e o arrastar usam.
function moveBy(layout, id, dir) {
    var next = clone(layout)
    var at = find(next, id)
    if (!at || !dir) return next
    var step = dir > 0 ? 1 : -1
    var target = at.index + step
    if (target >= 0 && target < next[at.zone].length)
        return move(next, id, at.zone, target)
    var zi = ZONES.indexOf(at.zone) + step
    if (zi < 0 || zi >= ZONES.length) return next
    var zone = ZONES[zi]
    return move(next, id, zone, step > 0 ? 0 : next[zone].length)
}
// Move N posicoes na leitura achatada esquerda->centro->direita
// (arrastar nas configuracoes cruza zona sem cerimonia).
function flatMove(layout, id, steps) {
    var next = clone(layout)
    var at = find(next, id)
    if (!at || !steps) return next
    var flat = []
    ZONES.forEach(function (z) {
        if (next[z].length === 0) flat.push({ zone: z, id: null })
        next[z].forEach(function (e) { flat.push({ zone: z, id: e.id }) })
    })
    var from = -1
    flat.forEach(function (f, i) { if (f.id === id) from = i })
    var to = Math.max(0, Math.min(flat.length - 1, from + steps))
    if (to === from) return next
    var moved = next[at.zone].splice(at.index, 1)[0]
    var target = flat[to]
    var list = next[target.zone]
    if (target.id === null) {
        list.splice(0, 0, moved)
        return next
    }
    var ti = -1
    list.forEach(function (e, i) { if (e.id === target.id) ti = i })
    list.splice(to > from ? ti + 1 : ti, 0, moved)
    return next
}
// Troca de zona mantendo a posicao relativa (setas esquerda/direita
// e botao de zona nas configuracoes).
function moveToZone(layout, id, zone) {
    var next = clone(layout)
    var at = find(next, id)
    if (!at || ZONES.indexOf(zone) < 0 || zone === at.zone) return next
    return move(next, id, zone,
        Math.min(at.index, next[zone].length))
}
function usedIds(layout) {
    var used = {}
    ZONES.forEach(function (z) {
        layout[z].forEach(function (e) { used[e.id] = true })
    })
    return used
}
function total(layout) {
    return layout.left.length + layout.center.length
        + layout.right.length
}
// Duplica a instancia logo depois da original, com id proprio
// (visibilidade e acoes proprias). Analisador nao duplica.
function duplicate(layout, id) {
    var next = clone(layout)
    var at = find(next, id)
    if (!at || total(next) >= MAX_ENTRIES) return next
    var copy = JSON.parse(JSON.stringify(at.entry))
    copy.id = freshId(copy.type, usedIds(next))
    next[at.zone].splice(at.index + 1, 0, copy)
    return next
}
function add(layout, type, zone) {
    var next = clone(layout)
    if (TYPES.indexOf(type) < 0 || total(next) >= MAX_ENTRIES)
        return next
    if (ZONES.indexOf(zone) < 0) zone = "right"
    next[zone].push(entry(type, freshId(type, usedIds(next))))
    return next
}
function remove(layout, id) {
    var next = clone(layout)
    var at = find(next, id)
    if (at) next[at.zone].splice(at.index, 1)
    return next
}
// Ajuste da instancia (texto do widget livre, largura do espacador).
function setEntry(layout, id, patch) {
    var next = clone(layout)
    var at = find(next, id)
    if (!at || !patch) return next
    if (at.entry.type === "text" && typeof patch.text === "string")
        at.entry.text = patch.text.slice(0, 80)
    if (at.entry.type === "spacer" && typeof patch.size === "number")
        at.entry.size = Math.max(2, Math.min(96, Math.round(patch.size)))
    return next
}
function typesPresent(layout) {
    var present = {}
    ZONES.forEach(function (z) {
        layout[z].forEach(function (e) { present[e.type] = true })
    })
    return present
}
// Agrupa entries vizinhas do mesmo grupo semantico numa ilha so
// (visual atual da direita). Fora de grupo, cada widget e sua
// propria capsula. Insere o filete interno do grupo de status
// (bandeja/gravacao | conectividade) e, nos estilos macOS/GNOME,
// o nome do app depois dos workspaces da esquerda.
function groups(entries, zone, appname) {
    var list = entries.slice()
    if (appname && zone === "left") {
        var at = -1
        for (var i = 0; i < list.length; i++)
            if (list[i].type === "workspaces") at = i
        if (at < 0)
            for (var j = 0; j < list.length; j++)
                if (list[j].type === "logo") at = j
        list.splice(at + 1, 0, { id: "_appname", type: "_appname" })
    }
    var out = []
    list.forEach(function (e) {
        var g = GROUPS[e.type] || ""
        var last = out[out.length - 1]
        if (g && last && last.key === g) last.entries.push(e)
        else out.push({ key: g || e.id, island: !!g, entries: [e] })
    })
    out.forEach(function (grp) {
        if (grp.key !== "status") return
        var es = grp.entries
        var cut = -1
        for (var i = 0; i < es.length; i++) {
            if (es[i].type === "tray" || es[i].type === "recording")
                cut = i
            else if (cut >= 0) break
        }
        if (cut >= 0 && cut < es.length - 1)
            es.splice(cut + 1, 0, { id: "_filete", type: "_filete" })
    })
    return out
}
// Zona central flanqueia o analisador: primeira metade a esquerda
// dele, resto a direita, ordem de leitura preservada.
function flankSplit(entries) {
    var cut = Math.ceil(entries.length / 2)
    return { left: entries.slice(0, cut), right: entries.slice(cut) }
}
// Intellihide: alguma janela do workspace ativo deste monitor
// invade a faixa da barra? windows vem do ws-events.py (--windows):
// [{monitor, workspace, x, y, w, h, floating, fullscreen}].
// bar = {x, y, w, h} em coordenadas do monitor.
function windowOverlapsBar(windows, screenName, activeWorkspace, bar) {
    if (!Array.isArray(windows) || !bar) return false
    for (var i = 0; i < windows.length; i++) {
        var w = windows[i]
        if (!w || w.monitor !== screenName) continue
        if (activeWorkspace !== undefined && activeWorkspace !== null
                && w.workspace !== activeWorkspace) continue
        if (w.x < bar.x + bar.w && w.x + w.w > bar.x
                && w.y < bar.y + bar.h && w.y + w.h > bar.y)
            return true
    }
    return false
}
function same(a, b) {
    return JSON.stringify(normalize(a)) === JSON.stringify(normalize(b))
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = { LEFT_DEFAULT: LEFT_DEFAULT,
        RIGHT_DEFAULT: RIGHT_DEFAULT, TYPES: TYPES, LOCKED: LOCKED,
        ZONES: ZONES, MAX_ENTRIES: MAX_ENTRIES, GROUPS: GROUPS,
        defaults: defaults, normalize: normalize, zoneOf: zoneOf,
        find: find, move: move, moveBy: moveBy, flatMove: flatMove,
        moveToZone: moveToZone, duplicate: duplicate, add: add,
        remove: remove, setEntry: setEntry,
        typesPresent: typesPresent, groups: groups,
        flankSplit: flankSplit,
        windowOverlapsBar: windowOverlapsBar, same: same }
}
