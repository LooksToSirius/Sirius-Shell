.pragma library
// Modelo puro dos icones da area de trabalho (apps fixados, pastas
// e arquivos sobre o wallpaper, estilo Windows). Sem QML aqui:
// geometria da grade, encaixe, troca de lugar, organizar e
// montagem de item sao funcoes puras testaveis em Node
// (tests/test_desktop_icons.py), mesmo padrao de widgetopts.js.
//
// Item gravado em Config.desktopIcons:
//   { uid, kind: "app"|"folder"|"file", ref, name, icon,
//     col, row, x, y }
// ref = id do .desktop (app) ou caminho absoluto (pasta/arquivo).
// col/row valem com alinhar a grade ligado; x/y guardam a posicao
// livre (alinhar desligado). Os dois pares andam juntos pra
// alternar o modo sem perder o lugar aproximado.

var MARGIN_X = 28
var TOP_Y = 76
var MAX_ITEMS = 120

function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

// Celula: icone + rotulo de ate 2 linhas embaixo. Largura cresce
// com o icone pra rotulo nao espremer nos tamanhos grandes.
function cellW(iconSize) { return Math.max(84, iconSize + 36) }
function cellH(iconSize) { return iconSize + 38 }
function pitchX(iconSize, spacing) { return cellW(iconSize) + spacing }
function pitchY(iconSize, spacing) { return cellH(iconSize) + spacing }
function cols(screenW, iconSize, spacing) {
    return Math.max(1, Math.floor((screenW - MARGIN_X * 2 + spacing)
                                  / pitchX(iconSize, spacing)))
}
function rows(screenH, iconSize, spacing) {
    return Math.max(1, Math.floor((screenH - TOP_Y - MARGIN_X + spacing)
                                  / pitchY(iconSize, spacing)))
}
function cellX(col, iconSize, spacing) {
    return MARGIN_X + col * pitchX(iconSize, spacing)
}
function cellY(row, iconSize, spacing) {
    return TOP_Y + row * pitchY(iconSize, spacing)
}
// Celula mais perto de um ponto (canto superior esquerdo do item),
// presa dentro da grade visivel.
function nearestCell(x, y, screenW, screenH, iconSize, spacing) {
    return {
        col: clamp(Math.round((x - MARGIN_X) / pitchX(iconSize, spacing)),
                   0, cols(screenW, iconSize, spacing) - 1),
        row: clamp(Math.round((y - TOP_Y) / pitchY(iconSize, spacing)),
                   0, rows(screenH, iconSize, spacing) - 1)
    }
}
function occupant(list, col, row, exceptUid) {
    for (var i = 0; i < list.length; i++)
        if (list[i].uid !== exceptUid
                && list[i].col === col && list[i].row === row)
            return list[i]
    return null
}
// Primeira celula livre, coluna por coluna de cima pra baixo
// (o jeito Windows de preencher a area de trabalho).
function findFreeCell(list, screenW, screenH, iconSize, spacing) {
    var cs = cols(screenW, iconSize, spacing)
    var rs = rows(screenH, iconSize, spacing)
    for (var c = 0; c < cs; c++)
        for (var r = 0; r < rs; r++)
            if (!occupant(list, c, r, "")) return { col: c, row: r }
    return null
}
function clone(list) { return JSON.parse(JSON.stringify(list || [])) }

// Move um item pra celula alvo. Ocupada: os dois trocam de lugar
// (nunca empilha nem some). Retorna a lista nova ou null se o uid
// nao existe.
function placeAt(list, uid, col, row, screenW, screenH, iconSize, spacing) {
    var next = clone(list)
    var it = null
    for (var i = 0; i < next.length; i++)
        if (next[i].uid === uid) it = next[i]
    if (!it) return null
    col = clamp(col, 0, cols(screenW, iconSize, spacing) - 1)
    row = clamp(row, 0, rows(screenH, iconSize, spacing) - 1)
    var other = occupant(next, col, row, uid)
    if (other) { other.col = it.col; other.row = it.row
                 other.x = cellX(other.col, iconSize, spacing)
                 other.y = cellY(other.row, iconSize, spacing) }
    it.col = col; it.row = row
    it.x = cellX(col, iconSize, spacing)
    it.y = cellY(row, iconSize, spacing)
    return next
}
// Posicao livre (alinhar desligado): prende dentro da tela e
// atualiza col/row aproximados pra voltar pra grade sem pulo.
function placeFree(list, uid, x, y, screenW, screenH, iconSize, spacing) {
    var next = clone(list)
    for (var i = 0; i < next.length; i++) {
        if (next[i].uid !== uid) continue
        next[i].x = clamp(Math.round(x), 0,
                          Math.max(0, screenW - cellW(iconSize)))
        next[i].y = clamp(Math.round(y), 0,
                          Math.max(0, screenH - cellH(iconSize)))
        var cell = nearestCell(next[i].x, next[i].y, screenW, screenH,
                               iconSize, spacing)
        next[i].col = cell.col; next[i].row = cell.row
        return next
    }
    return null
}
// Organizar: ordem alfabetica preenchendo coluna por coluna.
// Item alem da grade visivel fica onde estava (tela menor nao
// apaga posicao de tela maior).
function organize(list, screenW, screenH, iconSize, spacing) {
    var next = clone(list).sort(function (a, b) {
        return String(a.name || "").localeCompare(String(b.name || ""))
    })
    var cs = cols(screenW, iconSize, spacing)
    var rs = rows(screenH, iconSize, spacing)
    var idx = 0
    for (var c = 0; c < cs && idx < next.length; c++)
        for (var r = 0; r < rs && idx < next.length; r++) {
            next[idx].col = c; next[idx].row = r
            next[idx].x = cellX(c, iconSize, spacing)
            next[idx].y = cellY(r, iconSize, spacing)
            idx++
        }
    return next
}
// Ligou o alinhar: cada item encaixa na celula livre mais perto
// da posicao livre atual, sem empilhar.
function snapAll(list, screenW, screenH, iconSize, spacing) {
    var next = clone(list)
    var placed = []
    for (var i = 0; i < next.length; i++) {
        var want = nearestCell(next[i].x || 0, next[i].y || 0,
                               screenW, screenH, iconSize, spacing)
        var cell = occupant(placed, want.col, want.row, "")
            ? findFreeCell(placed, screenW, screenH, iconSize, spacing)
            : want
        if (cell) {
            next[i].col = cell.col; next[i].row = cell.row
            next[i].x = cellX(cell.col, iconSize, spacing)
            next[i].y = cellY(cell.row, iconSize, spacing)
        }
        placed.push(next[i])
    }
    return next
}
function basename(path) {
    var p = String(path || "").replace(/\/+$/, "")
    var i = p.lastIndexOf("/")
    return i >= 0 ? p.slice(i + 1) : p
}
function parentDir(path) {
    var p = String(path || "").replace(/\/+$/, "")
    var i = p.lastIndexOf("/")
    return i > 0 ? p.slice(0, i) : "/"
}
// Nome de icone do tema por extensao (so o nome; quem resolve o
// arquivo e Quickshell.iconPath com fallback).
function iconForPath(path, isFolder) {
    if (isFolder) return "folder"
    var name = basename(path).toLowerCase()
    var ext = name.indexOf(".") >= 0 ? name.split(".").pop() : ""
    var map = {
        png: "image-x-generic", jpg: "image-x-generic",
        jpeg: "image-x-generic", gif: "image-x-generic",
        webp: "image-x-generic", svg: "image-x-generic",
        mp3: "audio-x-generic", flac: "audio-x-generic",
        wav: "audio-x-generic", ogg: "audio-x-generic",
        mp4: "video-x-generic", mkv: "video-x-generic",
        webm: "video-x-generic", mov: "video-x-generic",
        pdf: "application-pdf", txt: "text-x-generic",
        md: "text-x-generic", zip: "application-x-archive",
        tar: "application-x-archive", gz: "application-x-archive",
        xz: "application-x-archive", "7z": "application-x-archive",
        desktop: "application-x-executable"
    }
    return map[ext] || "text-x-generic"
}
// Item novo ja posicionado na primeira celula livre. Mesmo
// kind+ref ja presente nao duplica (retorna null); teto de itens
// protege a grade e o settings.json de crescer sem fim.
function makeItem(list, kind, ref, name, icon, now,
                  screenW, screenH, iconSize, spacing) {
    if (!kind || !ref || list.length >= MAX_ITEMS) return null
    for (var i = 0; i < list.length; i++)
        if (list[i].kind === kind && list[i].ref === ref) return null
    var cell = findFreeCell(list, screenW, screenH, iconSize, spacing)
    if (!cell) return null
    return {
        uid: kind + "-" + now + "-" + list.length,
        kind: kind, ref: ref,
        name: name || basename(ref) || ref,
        icon: icon || iconForPath(ref, kind === "folder"),
        col: cell.col, row: cell.row,
        x: cellX(cell.col, iconSize, spacing),
        y: cellY(cell.row, iconSize, spacing)
    }
}
// Item novo perto do ponto clicado (menu de contexto): celula
// mais perto se livre, senao primeira vaga. Sem ponto, makeItem.
function makeItemAt(list, kind, ref, name, icon, now,
                    screenW, screenH, iconSize, spacing, nearX, nearY) {
    const item = makeItem(list, kind, ref, name, icon, now,
                          screenW, screenH, iconSize, spacing)
    if (!item || nearX === undefined || nearX < 0) return item
    const cell = nearestCell(nearX, nearY, screenW, screenH,
                             iconSize, spacing)
    if (occupant(list, cell.col, cell.row, "")) return item
    item.col = cell.col; item.row = cell.row
    item.x = cellX(cell.col, iconSize, spacing)
    item.y = cellY(cell.row, iconSize, spacing)
    return item
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = { MARGIN_X: MARGIN_X, TOP_Y: TOP_Y,
        MAX_ITEMS: MAX_ITEMS, cellW: cellW, cellH: cellH,
        cols: cols, rows: rows, cellX: cellX, cellY: cellY,
        nearestCell: nearestCell, occupant: occupant,
        findFreeCell: findFreeCell, placeAt: placeAt,
        placeFree: placeFree, organize: organize, snapAll: snapAll,
        basename: basename, parentDir: parentDir,
        iconForPath: iconForPath, makeItem: makeItem,
        makeItemAt: makeItemAt }
}
