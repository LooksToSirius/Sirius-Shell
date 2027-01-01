.pragma library
// Ordem de foco pura: leitura visual (cima pra baixo, esquerda
// pra direita), com tolerancia de linha para itens da mesma
// fileira nao trocarem de ordem por 1px de diferenca.
function sortFocusable(items, rowTolerance) {
    var tol = rowTolerance === undefined ? 12 : rowTolerance
    return items.slice().sort(function (a, b) {
        if (Math.abs(a.y - b.y) > tol) return a.y - b.y
        if (a.x !== b.x) return a.x - b.x
        return a.y - b.y
    })
}
function nextIndex(count, current, dir) {
    if (count <= 0) return -1
    if (current < 0) return dir < 0 ? count - 1 : 0
    return ((current + dir) % count + count) % count
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = { sortFocusable: sortFocusable,
        nextIndex: nextIndex }
}
