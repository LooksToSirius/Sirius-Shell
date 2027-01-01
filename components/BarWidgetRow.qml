import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"

// Linha rearranjavel de widget da barra: arrastar pela alca
// (cruza de zona), setas do teclado com foco (cima/baixo move na
// leitura esquerda-centro-direita, esquerda/direita troca de
// zona, Delete remove), ou botoes. A ordem so persiste ao soltar,
// arrastar nao grava settings a cada pixel.
//
// O arrasto encaixa nos slots reais das zonas (slotOffsets,
// medidos nas configuracoes ao pegar a alca): a linha pula de
// slot em slot e nunca fica sobre o rotulo CENTER nem sobre a
// linha do analisador. Passo fixo de 52px fazia isso: o pitch
// real da linha e 64 e a fronteira de zona tem cabecalho.
Item {
    id: root
    property string widgetId: ""
    property string title: ""
    // Posicao achatada entre todas as zonas (zona vazia conta
    // um slot), pra conta do arrastar.
    property int flatIndex: 0
    property int flatCount: 1
    // Y de cada slot relativo a esta linha, na ordem achatada.
    property var slotOffsets: []
    property bool on: true
    signal toggled()
    signal moveSteps(int steps)
    signal moveZone(int dir)
    signal cycleZone()
    signal duplicate()
    signal remove()
    signal settings()
    signal dragAboutToStart()
    Layout.fillWidth: true
    implicitHeight: 52
    z: dragArea.drag.active ? 10 : 0
    opacity: dragArea.drag.active ? 0.96 : 1
    scale: dragArea.drag.active ? Motion.cardHoverScale : 1
    Behavior on scale { NumberAnimation {
        duration: Motion.hover; easing.type: Motion.easeSettle } }
    // Arrastar move um proxy e a linha segue por transform
    // encaixada no slot mais perto: mexer no y de filho de
    // ColumnLayout brigaria com o layout.
    Item { id: dragProxy }
    function slotOffset(index) {
        if (slotOffsets && slotOffsets.length > index)
            return slotOffsets[index]
        return (index - flatIndex) * 64
    }
    function nearestSlot(y) {
        let best = flatIndex
        let bestDist = Infinity
        for (let i = 0; i < flatCount; i++) {
            const d = Math.abs(slotOffset(i) - y)
            if (d < bestDist) { bestDist = d; best = i }
        }
        return best
    }
    transform: Translate {
        y: dragArea.drag.active
            ? root.slotOffset(root.nearestSlot(dragProxy.y)) : 0 }
    // Fundo solido so arrastando: a linha nao se mistura com o
    // rotulo da zona nem com a linha vizinha.
    Rectangle {
        anchors.fill: parent
        radius: Design.radiusMd
        color: Design.surface2
        border.width: 1
        border.color: Design.hairline
        visible: dragArea.drag.active
    }
    RowLayout {
        anchors.fill: parent
        spacing: Design.space8
        Rectangle {
            id: dragHandle
            implicitWidth: 34; implicitHeight: 40
            radius: Design.radiusMd
            Layout.alignment: Qt.AlignVCenter
            color: dragArea.containsMouse || dragArea.drag.active
                ? Design.surface3 : Design.surface1
            border.width: activeFocus ? 2 : 0
            border.color: Design.focusRing
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: root.title
            Label { anchors.centerIn: parent; text: "⠿"
                font.pixelSize: Design.textTitle; color: Design.muted }
            Keys.onUpPressed: root.moveSteps(-1)
            Keys.onDownPressed: root.moveSteps(1)
            Keys.onLeftPressed: root.moveZone(-1)
            Keys.onRightPressed: root.moveZone(1)
            Keys.onDeletePressed: root.remove()
            MouseArea {
                id: dragArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: drag.active ? Qt.ClosedHandCursor
                    : Qt.OpenHandCursor
                preventStealing: true
                drag.target: dragProxy
                drag.axis: Drag.YAxis
                drag.minimumY: root.slotOffset(0)
                drag.maximumY: root.slotOffset(root.flatCount - 1)
                onPressed: {
                    root.dragAboutToStart()
                    dragHandle.forceActiveFocus()
                }
                onReleased: {
                    const steps = root.nearestSlot(dragProxy.y)
                        - root.flatIndex
                    dragProxy.y = 0
                    if (steps !== 0) root.moveSteps(steps)
                }
                onCanceled: dragProxy.y = 0
            }
        }
        SiriusSwitchRow {
            title: root.title
            Layout.fillWidth: true
            on: root.on
            onTapped: root.toggled()
        }
        BarRowBtn { glyph: "\uf013"; label: I18n.tr("Ajustes do widget")
            onTapped: root.settings() }
        BarRowBtn { glyph: "\uf0ec"; label: I18n.tr("Mover de zona")
            onTapped: root.cycleZone() }
        BarRowBtn { glyph: "\uf0c5"; label: I18n.tr("Duplicar widget")
            onTapped: root.duplicate() }
        BarRowBtn { glyph: "\uf1f8"; label: I18n.tr("Remover widget")
            onTapped: root.remove() }
        BarRowBtn { glyph: "\uf077"; label: I18n.tr("Mover para cima")
            enabledBtn: root.flatIndex > 0
            onTapped: root.moveSteps(-1) }
        BarRowBtn { glyph: "\uf078"; label: I18n.tr("Mover para baixo")
            enabledBtn: root.flatIndex < root.flatCount - 1
            onTapped: root.moveSteps(1) }
    }
}
