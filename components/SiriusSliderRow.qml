import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Slider unico da shell: trilho 8, thumb 16 (geometria do Panel).
// Aposenta o trilho 6 / thumb 18+dot de Settings/Welcome.
// API unificada: Panel usava glyph/name/value 0..1/moved(v) com
// rotulo em %; Settings/Welcome title/value/min/max/step/unit/
// decimals/changed(v). Os dois sinais disparam; name e alias de
// title; sem unit/decimals definidos, rotulo e % (uso do Panel).
Item {
    id: root
    implicitHeight: sliderLayout.implicitHeight
    property string glyph: ""
    property string title: ""
    property alias name: root.title
    property real value: 0
    property real min: 0
    property real max: 1
    property real step: 0 // 0 = continuo (Panel); Settings passa step explicito
    property string unit: ""
    property int decimals: -1
    property bool enabledRow: true
    signal moved(real v)
    signal changed(real v)
    Layout.fillWidth: true
    opacity: enabledRow ? 1 : Design.disabledOpacity
    readonly property real frac: Math.max(0, Math.min(1,
        (value - min) / Math.max(0.0001, max - min)))
    activeFocusOnTab: enabledRow
    Accessible.role: Accessible.Slider
    Accessible.name: title
    // FocusRing ancora no pai: dentro de um RowLayout ele virava
    // filho do layout com largura do pai e espremia badge+slider
    // na borda direita. Raiz Item + layout interno, como ActionRow.
    FocusRing { active: root.activeFocus }
    function nudge(dir, big) {
        if (!enabledRow) return
        const base = step > 0 ? step : (max - min) / 100
        let v = value + dir * base * (big ? 10 : 1)
        if (step > 0) v = Math.round(v / step) * step
        v = Math.max(min, Math.min(max, v))
        moved(v); changed(v)
    }
    Keys.onLeftPressed: nudge(-1, false)
    Keys.onDownPressed: nudge(-1, false)
    Keys.onRightPressed: nudge(1, false)
    Keys.onUpPressed: nudge(1, false)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_PageDown) {
            nudge(-1, true); event.accepted = true
        } else if (event.key === Qt.Key_PageUp) {
            nudge(1, true); event.accepted = true
        } else if (event.key === Qt.Key_Home) {
            moved(min); changed(min); event.accepted = true
        } else if (event.key === Qt.Key_End) {
            moved(max); changed(max); event.accepted = true
        }
    }
    RowLayout { id: sliderLayout; anchors.fill: parent
        spacing: Design.rowGap
    SiriusIconBadge { glyph: root.glyph; visible: root.glyph !== "" }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Design.space5
        RowLayout {
            Layout.fillWidth: true
            Label {
                text: root.title
                font.pixelSize: Design.textBody
                font.weight: Design.weightLabel
                color: Design.ink
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Label {
                // Panel (0..1 sem unidade) mostra %; Settings mostra
                // valor + unidade (decimals padrao 0, como antes)
                text: root.decimals >= 0
                    ? root.value.toFixed(root.decimals) + root.unit
                    : (root.min === 0 && root.max === 1 && root.unit === "")
                        ? Math.round(root.frac * 100) + "%"
                        : root.value.toFixed(0) + root.unit
                font.pixelSize: Design.textSmall
                color: Design.muted
                tabular: true
            }
        }
        Rectangle {
            id: track
            Layout.fillWidth: true
            height: 20
            color: "transparent"
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 8
                radius: Design.radiusXs
                color: Design.surface3
                Rectangle {
                    height: parent.height
                    radius: Design.radiusXs
                    color: Theme.primary
                    width: parent.width
                    transformOrigin: Item.Left
                    scale: root.frac
                    Behavior on scale {
                        NumberAnimation {
                            duration: dragArea.pressed ? 0 : Motion.hover
                            easing.type: Motion.easeSettle
                        }
                    }
                }
            }
            Rectangle {
                width: 16; height: 16
                radius: Design.radiusXs
                color: Design.ink
                anchors.verticalCenter: parent.verticalCenter
                // Translate com a mesma duracao do preenchimento:
                // antes o x do thumb saltava na hora e o fill
                // arrastava atras (desync em mudanca externa/tecla).
                x: -8
                transform: Translate {
                    x: Math.max(8, Math.min(track.width - 8,
                        track.width * root.frac))
                    Behavior on x { NumberAnimation {
                        duration: dragArea.pressed ? 0 : Motion.hover
                        easing.type: Motion.easeSettle } } }
                scale: dragArea.pressed ? 1 + (1 - Motion.pressScale) * 3
                    : dragArea.containsMouse ? Motion.hoverScale : 1
                Behavior on scale { NumberAnimation { duration: dragArea.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
            }
            MouseArea {
                id: dragArea
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function setFromX(mx) {
                    if (!root.enabledRow) return
                    let v = root.min + Math.max(0, Math.min(1, mx / width))
                        * (root.max - root.min)
                    if (root.step > 0) v = Math.round(v / root.step) * root.step
                    v = Math.max(root.min, Math.min(root.max, v))
                    root.moved(v)
                    root.changed(v)
                }
                onPressed: mouse => setFromX(mouse.x)
                onPositionChanged: mouse => { if (pressed) setFromX(mouse.x) }
            }
        }
    }
}
}
