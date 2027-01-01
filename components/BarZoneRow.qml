import QtQuick
import "../theme"
import "../config"
import "../config/barlayout.js" as BarLayout

// Fileira de uma zona da barra (Lego): agrupa vizinhos do mesmo
// grupo semantico numa ilha (visual atual) e instancia cada
// widget pelo tipo, via componentes que a Bar fornece.
// Visibilidade sempre pela condicao-fonte (entryVisibleFn),
// nunca por cap.visible: em QML, visible lido e a visibilidade
// EFETIVA e ilha que le filho invisivel cai pra false e nunca
// mais volta.
Row {
    id: zoneRow
    property var entries: []
    property string zone: ""
    property var entryVisibleFn: null
    property var groupWidthFn: null
    property var componentForFn: null
    spacing: Config.barOpt("spacing")
    Repeater {
        model: BarLayout.groups(zoneRow.entries, zoneRow.zone,
            Config.barStyle === "macos"
            || Config.barStyle === "gnome")
        delegate: Rectangle {
            required property var modelData
            visible: modelData.entries.some(
                e => zoneRow.entryVisibleFn(e))
            height: Config.barCapsuleHeight()
            width: zoneRow.groupWidthFn(groupRow, modelData.island)
            radius: height / 2
            color: modelData.island
                && Config.barStyle === "capsulas"
                ? Theme.capsuleColor : "transparent"
            Behavior on color { ColorAnimation {
                duration: Motion.content
                easing.type: Motion.easeOut } }
            Row { id: groupRow
                property bool island: parent.modelData.island
                x: (parent.width - width) / 2
                y: (parent.height - height) / 2
                spacing: Config.barStyle === "capsulas" ? 2
                    : Config.barOpt("spacing")
                Repeater {
                    model: parent.parent.modelData.entries
                    delegate: Loader {
                        required property var modelData
                        visible: zoneRow.entryVisibleFn(modelData)
                        sourceComponent:
                            zoneRow.componentForFn(modelData.type)
                        onLoaded: {
                            item.entry = modelData
                            if (item.grouped !== undefined)
                                item.grouped = parent.island
                        }
                    }
                }
            }
        }
    }
}
