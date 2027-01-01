import QtQuick
import "../theme"
import "../config"

// Menus moviveis (decisao do Rafael, 2027-01-01): o menu abre
// ancorado onde sempre abriu, pixel a pixel, e a alca discreta no
// topo permite arrastar pra onde quiser. Soltar perto da ancora
// reancora; clique duplo na alca tambem. Posicao livre e lembrada
// por menu e por monitor, normalizada, entao troca de resolucao
// mantem o lugar relativo. Compactos dividem uma posicao livre so
// (menuKey "compact"), o principal tem a dele ("panel").
//
// Movimento contido e elegante, sem deformacao: elevacao com
// sombra crescendo (lift), escala minima e inclinacao leve
// seguindo a velocidade horizontal, snap magnetico com borracha
// curta e encaixe suave ao soltar. Nada de gelatina.
//
// Contrato: quem usa informa menuKey, anchoredX/anchoredY (a
// posicao de fabrica), menuW/menuH, screenW/screenH e monitor, e
// liga margins.left/top em posX/posY. A alca se posiciona sozinha no
// topo central do menu (o pai ancora este item la).
Item {
    id: root
    property string menuKey: ""
    property real anchoredX: 0
    property real anchoredY: 0
    property real menuW: 0
    property real menuH: 0
    property real screenW: 1920
    property real screenH: 1080
    property string monitor: ""
    // So captura gesto com o menu aberto; fechado a mascara da
    // superficie ja bloqueia, isto e cinto e suspensorio.
    property bool active: true

    readonly property var saved:
        (Config.menuPositions || {})[menuKey] || null
    readonly property bool detached: !!(saved && saved.mode === "free"
        && (!saved.monitor || !monitor || saved.monitor === monitor)
        && typeof saved.x === "number" && typeof saved.y === "number")

    property bool dragging: false
    property bool settling: false
    property real dragX: 0
    property real dragY: 0
    readonly property real posX: dragging || settling ? dragX
        : detached ? clampX(saved.x * Math.max(1, screenW - menuW))
        : anchoredX
    readonly property real posY: dragging || settling ? dragY
        : detached ? clampY(saved.y * Math.max(1, screenH - menuH))
        : anchoredY

    // Elevacao 0..1: sombra e escala leem daqui. Estilos
    // minimalista/desligada nao elevam nem inclinam.
    property real lift: dragging && Motion.continuous ? 1 : 0
    Behavior on lift { NumberAnimation {
        duration: Motion.normal; easing.type: Motion.easeOut } }
    property real velX: 0
    readonly property real tilt: Motion.continuous
        ? Math.max(-1.4, Math.min(1.4, -velX * 0.0016)) : 0
    property bool snappedX: false
    property bool snappedY: false
    readonly property bool snapped: snappedX || snappedY

    function clampX(v) {
        return Math.max(Design.surfaceSide,
            Math.min(Math.max(Design.surfaceSide,
                screenW - menuW - Design.surfaceSide), v))
    }
    function clampY(v) {
        return Math.max(Design.surfaceSide,
            Math.min(Math.max(Design.surfaceSide,
                screenH - menuH - Design.surfaceSide), v))
    }
    // Snap magnetico: bordas, centro e a ancora original. Dentro
    // do limiar o menu cola no alvo mas segue o ponteiro com
    // borracha curta (25%), entao da pra puxar pra fora sem tranco.
    function snapAxis(v, targets) {
        let best = null, bestDist = 19
        for (const t of targets) {
            const d = Math.abs(v - t)
            if (d < bestDist) { bestDist = d; best = t }
        }
        if (best === null) return { value: v, target: null }
        return { value: best + (v - best) * 0.25, target: best }
    }
    function targetsX() {
        return [Design.surfaceSide, (screenW - menuW) / 2,
            screenW - menuW - Design.surfaceSide, anchoredX]
    }
    function targetsY() {
        return [Design.surfaceSide, anchoredY, (screenH - menuH) / 2,
            screenH - menuH - Design.surfaceSide]
    }
    function saveFree(px, py) {
        Config.setMenuPosition(menuKey, { mode: "free",
            monitor: monitor,
            x: px / Math.max(1, screenW - menuW),
            y: py / Math.max(1, screenH - menuH) })
    }
    // Reancorar com morfose de volta: desliza ate a ancora com
    // encaixe suave e so entao volta ao modo ancorado.
    function reanchor() {
        if (dragging) return
        dragX = posX; dragY = posY
        settling = true
        settleAnim.toX = anchoredX; settleAnim.toY = anchoredY
        settleAnim.reanchoring = true
        settleAnim.restart()
    }
    function settleTo(px, py) {
        dragX = posX; dragY = posY
        settling = true
        settleAnim.toX = px; settleAnim.toY = py
        settleAnim.reanchoring = false
        settleAnim.restart()
    }
    ParallelAnimation {
        id: settleAnim
        property real toX: 0
        property real toY: 0
        property bool reanchoring: false
        NumberAnimation { target: root; property: "dragX"
            to: settleAnim.toX; duration: Motion.normal
            easing.type: Motion.easeReveal
            easing.overshoot: Motion.overshoot * 0.55 }
        NumberAnimation { target: root; property: "dragY"
            to: settleAnim.toY; duration: Motion.normal
            easing.type: Motion.easeReveal
            easing.overshoot: Motion.overshoot * 0.55 }
        onFinished: {
            root.settling = false
            if (reanchoring)
                Config.setMenuPosition(root.menuKey,
                    { mode: "anchored" })
        }
    }
    // Velocidade decai sozinha: parar de mover endireita o menu.
    Timer { interval: 16; repeat: true; running: root.dragging
        onTriggered: root.velX *= 0.82 }

    width: 148; height: 22
    activeFocusOnTab: active
    Accessible.role: Accessible.Button
    Accessible.name: I18n.tr("Arrastar menu")
    Accessible.description: I18n.tr(
        "Arraste para mover o menu. Clique duplo volta ao lugar padrão.")
    Keys.onEscapePressed: event => {
        if (root.dragging) { handle.cancelDrag(); event.accepted = true }
    }
    Keys.onPressed: event => {
        const step = event.modifiers & Qt.ShiftModifier ? 32 : 8
        let dx = 0, dy = 0
        if (event.key === Qt.Key_Left) dx = -step
        else if (event.key === Qt.Key_Right) dx = step
        else if (event.key === Qt.Key_Up) dy = -step
        else if (event.key === Qt.Key_Down) dy = step
        else if (event.key === Qt.Key_Return
                 || event.key === Qt.Key_Enter) {
            root.reanchor(); event.accepted = true; return
        } else return
        const nx = root.clampX(root.posX + dx)
        const ny = root.clampY(root.posY + dy)
        root.saveFree(nx, ny)
        event.accepted = true
    }
    FocusRing { active: root.activeFocus }

    Rectangle {
        id: grip
        anchors.centerIn: parent
        width: root.dragging ? 58 : handle.containsMouse ? 50 : 42
        height: 5; radius: Design.radiusPill
        color: root.snapped && root.dragging ? Theme.primary
            : Design.faint
        opacity: root.dragging ? 0.95
            : handle.containsMouse || root.activeFocus ? 0.8 : 0.38
        Behavior on width { NumberAnimation {
            duration: Motion.fast; easing.type: Motion.easeOut } }
        Behavior on opacity { NumberAnimation {
            duration: Motion.fast; easing.type: Motion.easeOut } }
        Behavior on color { ColorAnimation {
            duration: Motion.fast; easing.type: Motion.easeOut } }
    }
    MouseArea {
        id: handle
        anchors.fill: parent
        enabled: root.active
        hoverEnabled: true
        cursorShape: root.dragging ? Qt.ClosedHandCursor
            : Qt.OpenHandCursor
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property real lastRawX: 0
        property real lastRawY: 0
        property double lastT: 0
        property bool moved: false
        function cancelDrag() {
            if (!root.dragging) return
            root.dragging = false
            root.velX = 0; root.snappedX = false; root.snappedY = false
            root.settleTo(startX, startY)
        }
        onPressed: mouse => {
            root.forceActiveFocus()
            settleAnim.stop(); root.settling = false
            pressX = mouse.x; pressY = mouse.y
            startX = root.posX; startY = root.posY
            root.dragX = startX; root.dragY = startY
            lastRawX = startX; lastRawY = startY
            lastT = Date.now(); moved = false
        }
        onPositionChanged: mouse => {
            if (!pressed) return
            // A janela anda junto: a coordenada local do ponteiro
            // desconta o quanto o menu ja andou. Somar o deslocamento
            // atual de volta recupera o delta global de verdade.
            const rawX = startX + (mouse.x - pressX)
                + (root.dragX - startX)
            const rawY = startY + (mouse.y - pressY)
                + (root.dragY - startY)
            if (!root.dragging) {
                if (Math.abs(rawX - startX) < 6
                        && Math.abs(rawY - startY) < 6) return
                root.dragging = true
                root.dragX = startX; root.dragY = startY
            }
            moved = true
            const now = Date.now()
            const dt = Math.max(1, now - lastT) / 1000
            const vx = (rawX - lastRawX) / dt
            root.velX = root.velX * 0.55 + vx * 0.45
            lastRawX = rawX; lastRawY = rawY; lastT = now
            const sx = root.snapAxis(root.clampX(rawX),
                root.targetsX())
            const sy = root.snapAxis(root.clampY(rawY),
                root.targetsY())
            root.snappedX = sx.target !== null
            root.snappedY = sy.target !== null
            // Coalesce por pixel inteiro: margin igual nao vira
            // commit novo no compositor.
            const nx = Math.round(root.clampX(sx.value))
            const ny = Math.round(root.clampY(sy.value))
            if (nx !== root.dragX) root.dragX = nx
            if (ny !== root.dragY) root.dragY = ny
        }
        onReleased: {
            if (!root.dragging) return
            root.dragging = false
            root.velX = 0
            const wasSnappedX = root.snappedX
            const wasSnappedY = root.snappedY
            root.snappedX = false; root.snappedY = false
            // Soltou colado na ancora: reancora com morfose.
            if (Math.abs(root.dragX - root.anchoredX) < 19
                    && Math.abs(root.dragY - root.anchoredY) < 19) {
                root.settleTo(root.anchoredX, root.anchoredY)
                settleAnim.reanchoring = true
                return
            }
            const fx = wasSnappedX
                ? root.snapAxis(root.dragX, root.targetsX()).target
                : root.dragX
            const fy = wasSnappedY
                ? root.snapAxis(root.dragY, root.targetsY()).target
                : root.dragY
            const px = root.clampX(fx === null ? root.dragX : fx)
            const py = root.clampY(fy === null ? root.dragY : fy)
            root.saveFree(px, py)
            // Encaixe suave no alvo do snap, sem pulo seco.
            if (px !== root.dragX || py !== root.dragY)
                root.settleTo(px, py)
        }
        onDoubleClicked: root.reanchor()
    }
}
