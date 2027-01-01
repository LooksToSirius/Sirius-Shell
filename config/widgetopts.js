.pragma library
// Modelo puro dos ajustes por instancia de widget da barra e das
// acoes de clique/scroll. Os ajustes vivem em
// Config.widgets[id] = { actions: {left,right,middle,scrollUp,
// scrollDown}, opts: {...} }; instancia duplicada (clock#2) tem
// ajustes proprios e, sem ajuste proprio, herda os do tipo.
// Sem ajuste gravado, tudo segue o comportamento de sempre:
// padrao conservador pra maquina fraca, teto alto so opt-in.
var GESTURES = ["left", "right", "middle", "scrollUp", "scrollDown"]
// Acoes que a UI oferece. "none" e clique morto explicito;
// "" (ausente) e o padrao do widget, resolvido em defaultAction.
var ACTIONS = ["none", "startmenu", "launcher", "overview",
    "settings", "notifications", "powermenu", "player",
    "play-pause", "next", "previous", "mute", "volume-up",
    "volume-down", "workspace-next", "workspace-prev",
    "caffeine", "dnd", "toggle-wifi", "toggle-bluetooth",
    "menu-system", "menu-network", "menu-bluetooth", "menu-audio",
    "menu-battery", "menu-clipboard", "menu-privacy", "menu-clock",
    "controlcenter-media", "tasks", "wallpaper", "capture-region",
    "clipboard", "lock", "capture-record", "run-command"]
var SCROLL_ACTIONS = ["none", "volume-up", "volume-down", "next",
    "previous", "workspace-next", "workspace-prev", "mute",
    "caffeine", "dnd", "run-command"]
var DEFAULT_ACTIONS = {
    logo: { left: "startmenu", right: "settings" },
    workspaces: { left: "overview",
        scrollUp: "workspace-prev", scrollDown: "workspace-next" },
    system: { left: "menu-system" },
    analyzer: { left: "controlcenter-media" },
    media: { left: "controlcenter-media", middle: "play-pause",
        right: "next", scrollUp: "volume-up",
        scrollDown: "volume-down" },
    privacy: { left: "menu-privacy" },
    network: { left: "menu-network", right: "toggle-wifi" },
    bluetooth: { left: "menu-bluetooth",
        right: "toggle-bluetooth" },
    audio: { left: "menu-audio", right: "mute", middle: "mute",
        scrollUp: "volume-up", scrollDown: "volume-down" },
    clipboard: { left: "menu-clipboard", right: "clipboard" },
    battery: { left: "menu-battery" },
    notifications: { left: "notifications", right: "dnd" },
    clock: { left: "menu-clock" },
    caffeine: { left: "caffeine" },
    session: { left: "powermenu" },
    text: {},
    command: { left: "run-command" },
    spacer: {}, separator: {}, tray: {},
    recording: { left: "capture-record" }
}
function typeOf(id) { return String(id || "").split("#")[0] }
function defaultAction(id, gesture) {
    var d = DEFAULT_ACTIONS[typeOf(id)]
    return (d && d[gesture]) || ""
}
// Acao gravada da instancia vence; sem ela, a do tipo; sem
// nenhuma, o padrao. "none" gravado e escolha, nao ausencia.
function resolveAction(widgets, id, gesture) {
    var w = widgets || {}
    var own = w[id] && w[id].actions
        ? w[id].actions[gesture] : undefined
    if (own !== undefined && own !== "") return own
    var base = w[typeOf(id)] && w[typeOf(id)].actions
        ? w[typeOf(id)].actions[gesture] : undefined
    if (base !== undefined && base !== "") return base
    return defaultAction(id, gesture)
}
// Acao como a UI mostra: "" = padrao (o chip diz qual e).
function storedAction(widgets, id, gesture) {
    var w = widgets || {}
    var own = w[id] && w[id].actions
        ? w[id].actions[gesture] : undefined
    return own === undefined ? "" : own
}
function optsOf(widgets, id) {
    var w = widgets || {}
    var own = (w[id] && w[id].opts) || {}
    var base = (w[typeOf(id)] && w[typeOf(id)].opts) || {}
    var out = {}
    for (var k in base) out[k] = base[k]
    for (var k2 in own) out[k2] = own[k2]
    return out
}
function opt(widgets, id, key, fallback) {
    var o = optsOf(widgets, id)
    return o[key] === undefined ? fallback : o[key]
}
function clampNum(v, lo, hi, fallback) {
    var n = typeof v === "number" ? v : parseFloat(v)
    if (!isFinite(n)) return fallback
    return Math.max(lo, Math.min(hi, n))
}
// Widget de comando: intervalo minimo de 2s (nada de loop
// apertado por engano), padrao calmo de 30s, teto de 1h.
// Timeout padrao 5s, teto 30s: comando travado nao acumula.
function commandInterval(v) {
    return Math.round(clampNum(v, 2, 3600, 30))
}
function commandTimeout(v) {
    return Math.round(clampNum(v, 1, 30, 5))
}
// Chave unica da coleta: mesma instancia em dois monitores
// roda uma vez so; instancias diferentes rodam separado.
function commandKey(id, opts) {
    var o = opts || {}
    return String(id) + "|" + commandInterval(o.interval)
        + "|" + commandTimeout(o.timeout) + "|"
        + String(o.command || "")
}
function cleanColor(v) {
    return typeof v === "string"
        && /^#[0-9a-fA-F]{6}$/.test(v) ? v.toLowerCase() : ""
}
function widgetScale(v) { return clampNum(v, 70, 150, 100) / 100 }
// Relogio por instancia: modo global segue as chaves antigas
// (clockFormat/clockShowDate/clockShowSeconds); 12/24/free sao
// da instancia. Formato livre e formato Qt (ex.: ddd dd/MM HH:mm),
// cortado pra nao virar parede de texto na barra.
function clockSpec(opts, global) {
    var o = opts || {}
    var g = global || {}
    var mode = o.clockMode || "global"
    if (mode === "free") {
        var free = typeof o.clockFree === "string"
            ? o.clockFree.slice(0, 48) : ""
        return { format: free || "HH:mm", showDate: false,
            seconds: /s/.test(free) }
    }
    var is12 = mode === "12" ? true : mode === "24" ? false
        : g.format === "12"
    var seconds = o.clockSeconds === undefined
        ? !!g.seconds : !!o.clockSeconds
    var showDate = o.clockDate === undefined
        ? !!g.showDate : !!o.clockDate
    return { format: is12
            ? (seconds ? "h:mm:ss AP" : "h:mm AP")
            : (seconds ? "HH:mm:ss" : "HH:mm"),
        showDate: showDate, seconds: seconds }
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = { GESTURES: GESTURES, ACTIONS: ACTIONS,
        SCROLL_ACTIONS: SCROLL_ACTIONS,
        DEFAULT_ACTIONS: DEFAULT_ACTIONS, typeOf: typeOf,
        defaultAction: defaultAction,
        resolveAction: resolveAction,
        storedAction: storedAction, optsOf: optsOf, opt: opt,
        clampNum: clampNum, commandInterval: commandInterval,
        commandTimeout: commandTimeout, commandKey: commandKey,
        cleanColor: cleanColor, widgetScale: widgetScale,
        clockSpec: clockSpec }
}
