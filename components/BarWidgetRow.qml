import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"

// Linha rearranjavel de widget da barra: arrastar pela alca
// (cruza de zona), setas do teclado com foco (cima/baixo move na
// leitura esquerda-centro-direita, esquerda/direita troca de
// zona, Delete remove), ou botoes. A ordem so persiste ao soltar,
// arrastar nao grava settings a cada pixel. Altura fixa para a
// conta de indice ser exata.
RowLayout {
    id: root
    property string widgetId: ""
    property string title: ""
    // Posicao achatada entre todas as zonas, pra conta do arrastar.
    property int flatIndex: 0
    property int flatCount: 1
    property bool on: true
    signal toggled()
    signal moveSteps(int steps)
    signal moveZone(int dir)
    signal cycleZone()
    signal duplicate()
    signal remove()
    signal settings()
    Layout.fillWidth: true
    spacing: Design.space8
    height: 52
    z: dragArea.drag.active ? 10 : 0
    opacity: dragArea.drag.active ? 0.92 : 1
    scale: dragArea.drag.active ? Motion.cardHoverScale : 1
    Behavior on scale { NumberAnimation {
        duration: Motion.hover; easing.type: Motion.easeSettle } }
    // Arrastar move um proxy e a linha segue por transform: mexer
    // no y de filho de ColumnLayout brigaria com o layout.
    Item { id: dragProxy }
    transform: Translate { y: dragProxy.y }

    Rectangle {
        width: 34; height: 40; radius: Design.radiusMd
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
            drag.minimumY: -root.flatIndex * 52
            drag.maximumY: (root.flatCount - 1 - root.flatIndex) * 52
            onPressed: root.forceActiveFocus()
            onReleased: {
                const steps = Math.round(dragProxy.y / 52)
                dragProxy.y = 0
                if (steps !== 0) root.moveSteps(steps)
            }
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
