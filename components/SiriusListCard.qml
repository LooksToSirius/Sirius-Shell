import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Card de lista densa: pad 6, spacing 2 (linhas com hover proprio).
Rectangle {
    default property alias items: listCol.data
    Layout.fillWidth: true
    radius: Design.radiusLg
    color: Design.surface1
    implicitHeight: listCol.implicitHeight + Design.space12
    ColumnLayout {
        id: listCol
        anchors.fill: parent
        anchors.margins: Design.listPad
        spacing: Design.space2
    }
}
