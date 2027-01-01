import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"

// Linha rearranjavel de widget da barra: arrastar pela alca,
// setas do teclado com foco, ou botoes subir/descer. A ordem so
// persiste ao soltar (moveTo), arrastar nao grava settings a cada
// pixel. Altura fixa para a conta de indice ser exata.
RowLayout {
    id: root
    property string widgetId: ""
    property string title: ""
    property int index: 0
    property int count: 1
    property bool on: true
    signal toggled()
    signal moveTo(int index)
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
        Keys.onUpPressed: root.moveTo(Math.max(0, root.index - 1))
        Keys.onDownPressed: root.moveTo(
            Math.min(root.count - 1, root.index + 1))
        MouseArea {
            id: dragArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: drag.active ? Qt.ClosedHandCursor
                : Qt.OpenHandCursor
            preventStealing: true
            drag.target: dragProxy
            drag.axis: Drag.YAxis
            drag.minimumY: -root.index * 52
            drag.maximumY: (root.count - 1 - root.index) * 52
            onPressed: root.forceActiveFocus()
            onReleased: {
                const steps = Math.round(dragProxy.y / 52)
                dragProxy.y = 0
                if (steps !== 0)
                    root.moveTo(Math.max(0, Math.min(root.count - 1,
                        root.index + steps)))
            }
        }
    }
    SiriusSwitchRow {
        title: root.title
        Layout.fillWidth: true
        on: root.on
        onTapped: root.toggled()
    }
    Rectangle { width: 30; height: 30; radius: Design.radiusPill
        color: Design.veilFaint; Layout.alignment: Qt.AlignVCenter
        opacity: root.index > 0 ? 1 : Design.disabledOpacity
        Label { anchors.centerIn: parent; text: "↑"
            font.pixelSize: Design.textTitle }
        MouseArea { anchors.fill: parent
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onClicked: root.moveTo(root.index - 1) } }
    Rectangle { width: 30; height: 30; radius: Design.radiusPill
        color: Design.veilFaint; Layout.alignment: Qt.AlignVCenter
        opacity: root.index < root.count - 1
            ? 1 : Design.disabledOpacity
        Label { anchors.centerIn: parent; text: "↓"
            font.pixelSize: Design.textTitle }
        MouseArea { anchors.fill: parent
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onClicked: root.moveTo(root.index + 1) } }
}
