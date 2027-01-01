import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"

// Botao compacto da linha de widget da barra (extraido de
// BarWidgetRow: componente inline dentro de RowLayout nao
// registra o tipo e quebrava o reload, 2027-01-01).
Rectangle {
    property string glyph: ""
    property string label: ""
    property bool enabledBtn: true
    signal tapped()
    implicitWidth: 30; implicitHeight: 30; radius: Design.radiusPill
    color: Design.veilFaint; Layout.alignment: Qt.AlignVCenter
    opacity: enabledBtn ? 1 : Design.disabledOpacity
    activeFocusOnTab: enabledBtn
    border.width: activeFocus ? 2 : 0
    border.color: Design.focusRing
    Accessible.role: Accessible.Button
    Accessible.name: label
    Icon { anchors.centerIn: parent; glyph: parent.glyph
        font.pixelSize: Design.textSmall }
    MouseArea { anchors.fill: parent
        cursorShape: Qt.PointingHandCursor; preventStealing: true
        onClicked: if (parent.enabledBtn) parent.tapped() }
    Keys.onReturnPressed: if (enabledBtn) tapped()
    Keys.onSpacePressed: if (enabledBtn) tapped()
}
