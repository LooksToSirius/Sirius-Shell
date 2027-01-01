import QtQuick
import "focus.js" as Focus

// Escopo de teclado de um painel: Tab/Shift+Tab percorrem os
// itens activeFocusOnTab visiveis em ordem de leitura visual,
// com volta no fim. Setas nao sao roubadas aqui: cada controle
// usa as suas (slider, segmentado, grade do launcher).
//
// Quem usa envolve o conteudo do painel e liga `active` ao open.
// ensureVisible(item) avisa o painel para rolar ate o item focado
// quando ele vive dentro de Flickable.
FocusScope {
    id: root
    property bool active: false
    // Superficie onde coletar; vazio coleta os proprios filhos.
    // Permite ligar o escopo sem reestruturar o layout do painel.
    property var targetItem: null
    signal ensureVisible(var item)

    function collect(item, out) {
        if (!item || item.visible === false) return
        if (item !== root && item.activeFocusOnTab
                && item.enabled !== false && item.width > 0
                && item.height > 0) {
            const p = item.mapToItem(targetItem || root, 0, 0)
            out.push({ item: item, x: p.x, y: p.y })
        }
        const kids = item.children || []
        for (let i = 0; i < kids.length; i++) collect(kids[i], out)
        // Repeater/Loader guardam o conteudo em data, nao children.
        const data = item.data || []
        for (let i = 0; i < data.length; i++)
            if (data[i] !== item && kids.indexOf(data[i]) < 0)
                collect(data[i], out)
    }
    function focusables() {
        const out = []
        collect(targetItem || root, out)
        return Focus.sortFocusable(out).map(e => e.item)
    }
    function move(dir) {
        const items = focusables()
        if (items.length === 0) return false
        let current = -1
        for (let i = 0; i < items.length; i++)
            if (items[i].activeFocus) { current = i; break }
        const next = items[Focus.nextIndex(items.length, current, dir)]
        next.forceActiveFocus()
        ensureVisible(next)
        return true
    }
    function focusFirst() { return move(1) }
    Keys.onTabPressed: event => {
        if (root.active && root.move(1)) event.accepted = true
    }
    Keys.onBacktabPressed: event => {
        if (root.active && root.move(-1)) event.accepted = true
    }
}
