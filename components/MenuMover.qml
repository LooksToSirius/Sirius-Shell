import QtQuick
import Quickshell
import Quickshell.Io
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
// sombra crescendo (lift) e inclinacao leve seguindo a
// velocidade horizontal, snap magnetico com borracha curta e
// encaixe suave ao soltar. Nada de gelatina, nada de escala no
// arrasto (a escala com Behavior reiniciando a cada evento e a
// inclinacao saturando em velocidade alta faziam o menu ampliar
// e diminuir rapido, enorme, ao mexer o mouse depressa).
//
// Contrato: quem usa informa menuKey, anchoredX/anchoredY (a
// posicao de fabrica), menuW/menuH, screenW/screenH e monitor, e
// liga margins.left/top em posX/posY. A alca se posiciona sozinha no
// topo central do menu (o pai ancora este item la).
//
// Arrasto 1:1 (correcao 2027-01-01): durante o gesto a JANELA nao
// anda. Quem usa expande a superficie pra tela cheia com margem 0
// e mascara cheia, e o conteudo segue posX/posY dentro dela, como
// os widgets de desktop. Mover a janela por margins a cada evento
// criava realimentacao com o compositor (coordenada local velha,
// blur recompondo, cursor saindo da mascara) e o menu parava no
// meio do caminho, alca bem acima do cursor. Ao soltar, a janela
// volta ao tamanho do menu ja na posicao final: sem salto visual.
// A posicao vem do cursor GLOBAL do Hyprland (scripts/cursorpos.py,
// so durante o gesto), nunca da coordenada local do MouseArea: a
// local desconta o quanto o menu ja andou e os eventos chegam
// atrasados/coalescidos, entao o menu ficava pra tras e nunca
// alcancava o cursor parado. Sem Hyprland, cai pra coordenada
// local como reserva.
Item {
    id: root
    property string menuKey: ""
    property real anchoredX: 0
    property real anchoredY: 0
    property real menuW: 0
    property real menuH: 0
    property real screenW: 1920
    property real screenH: 1080
    // Origem do monitor no layout global (cursorpos e global,
    // posX/posY sao locais ao monitor).
    property real screenX: 0
    property real screenY: 0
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

    // Elevacao 0..1: so a sombra le daqui (sem escala no
    // arrasto). Estilos minimalista/desligada nao elevam nem
    // inclinam.
    property real lift: dragging && Motion.continuous ? 1 : 0
    Behavior on lift { NumberAnimation {
        duration: Motion.normal; easing.type: Motion.easeOut } }
    property real velX: 0
    // Inclinacao contida: teto baixo e ganho pequeno, velocidade
    // ja vem suavizada e limitada em applyRaw. Mexer rapido nao
    // pode virar o menu de um lado pro outro.
    readonly property real tilt: Motion.continuous
        ? Math.max(-0.8, Math.min(0.8, -velX * 0.00045)) : 0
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
        onTriggered: root.velX *= 0.86 }

    // Aplica a posicao bruta do arrasto (antes de snap/clamp) com
    // velocidade suavizada e limitada: dt minimo e teto de
    // velocidade impedem a inclinacao de explodir em gesto rapido
    // ou evento atrasado acumulado.
    property real lastRawX: 0
    property real lastRawY: 0
    property double lastT: 0
    function applyRaw(rawX, rawY) {
        const now = Date.now()
        const dt = Math.max(8, now - lastT) / 1000
        const vx = Math.max(-2500, Math.min(2500,
            (rawX - lastRawX) / dt))
        velX = velX * 0.7 + vx * 0.3
        lastRawX = rawX; lastRawY = rawY; lastT = now
        const sx = snapAxis(clampX(rawX), targetsX())
        const sy = snapAxis(clampY(rawY), targetsY())
        snappedX = sx.target !== null
        snappedY = sy.target !== null
        const nx = Math.round(clampX(sx.value))
        const ny = Math.round(clampY(sy.value))
        if (nx !== dragX) dragX = nx
        if (ny !== dragY) dragY = ny
    }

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
        property bool moved: false
        // Cursor global (Hyprland): primeira amostra depois do
        // clique vira a origem; dai o menu anda o mesmo tanto que
        // o cursor, 1:1, sem depender de evento local atrasado.
        property bool cursorSeen: false
        // Amostra continua enquanto o ponteiro esta na alca: no
        // clique a origem ja e conhecida, sem um passo de atraso
        // do processo ligando.
        property real streamX: 0
        property real streamY: 0
        property double streamT: 0
        property real pressGlobalX: 0
        property real pressGlobalY: 0
        property real lastGlobalX: 0
        property real lastGlobalY: 0
        function stopCursor() {
            if (!containsMouse) cursorProc.running = false
        }
        function cancelDrag() {
            stopCursor()
            if (!root.dragging) return
            root.dragging = false
            root.velX = 0; root.snappedX = false; root.snappedY = false
            root.settleTo(startX, startY)
        }
        function globalMoved(gx, gy) {
            if (!pressed) return
            if (!cursorSeen) {
                cursorSeen = true
                pressGlobalX = gx; pressGlobalY = gy
                lastGlobalX = gx; lastGlobalY = gy
                return
            }
            lastGlobalX = gx; lastGlobalY = gy
            const rawX = startX + (gx - pressGlobalX)
            const rawY = startY + (gy - pressGlobalY)
            if (!root.dragging) {
                if (Math.abs(rawX - startX) < 6
                        && Math.abs(rawY - startY) < 6) return
                root.dragging = true
                root.dragX = startX; root.dragY = startY
                root.lastRawX = startX; root.lastRawY = startY
                root.lastT = Date.now()
            }
            moved = true
            root.applyRaw(rawX, rawY)
        }
        Process {
            id: cursorProc
            command: ["python3",
                Quickshell.shellDir + "/scripts/cursorpos.py"]
            stdout: SplitParser {
                onRead: line => {
                    const parts = line.trim().split(" ")
                    if (parts.length !== 2) return
                    handle.streamX = parseInt(parts[0]) - root.screenX
                    handle.streamY = parseInt(parts[1]) - root.screenY
                    handle.streamT = Date.now()
                    if (handle.pressed)
                        handle.globalMoved(handle.streamX,
                                           handle.streamY)
                }
            }
        }
        onPressed: mouse => {
            root.forceActiveFocus()
            settleAnim.stop(); root.settling = false
            pressX = mouse.x; pressY = mouse.y
            startX = root.posX; startY = root.posY
            root.dragX = startX; root.dragY = startY
            root.lastRawX = startX; root.lastRawY = startY
            root.lastT = Date.now(); moved = false
            if (streamT > 0) {
                cursorSeen = true
                pressGlobalX = streamX; pressGlobalY = streamY
                lastGlobalX = streamX; lastGlobalY = streamY
            } else cursorSeen = false
            cursorProc.running = true
        }
        onEntered: cursorProc.running = true
        onExited: if (!pressed) {
            cursorProc.running = false; streamT = 0
        }
        onPositionChanged: mouse => {
            if (!pressed || cursorSeen) return
            // Reserva sem Hyprland/cursor global: coordenada local
            // descontando o quanto o menu ja andou.
            const rawX = startX + (mouse.x - pressX)
                + (root.dragX - startX)
            const rawY = startY + (mouse.y - pressY)
                + (root.dragY - startY)
            if (!root.dragging) {
                if (Math.abs(rawX - startX) < 6
                        && Math.abs(rawY - startY) < 6) return
                root.dragging = true
                root.dragX = startX; root.dragY = startY
                root.lastRawX = startX; root.lastRawY = startY
                root.lastT = Date.now()
            }
            moved = true
            root.applyRaw(rawX, rawY)
        }
        onReleased: {
            stopCursor()
            if (!root.dragging) return
            // Ultima posicao global conhecida fecha o gesto mesmo
            // se o ultimo evento local nao chegou.
            if (cursorSeen)
                root.applyRaw(
                    startX + (lastGlobalX - pressGlobalX),
                    startY + (lastGlobalY - pressGlobalY))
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
