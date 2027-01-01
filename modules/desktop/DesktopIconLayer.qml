import Quickshell
import QtQuick
import "../../theme"
import "../../config"
import "../../components"
import "desktopicons.js" as Icons

// Camada dos icones da area de trabalho: grade sobre o wallpaper,
// arrastar com encaixe (ou livre), selecionar, clique duplo abre,
// botao direito pede o menu de contexto pro Desktop.qml. So existe
// com Config.desktopIconsEnabled (Loader no Desktop.qml): desligado
// nao cria delegate, processo nem timer.
Item {
    id: layer
    property string selectedUid: ""
    property string renamingUid: ""
    property string draggingUid: ""
    signal openRequested(string uid)
    signal contextRequested(real x, real y, string uid)
    signal dropped(string uid, real x, real y)
    signal renameCommitted(string uid, string name)

    readonly property int iconSize: Config.desktopIconSize
    readonly property int spacing: Config.desktopIconSpacing
    readonly property int cellW: Icons.cellW(iconSize)
    readonly property int cellH: Icons.cellH(iconSize)

    // Pontos da grade so enquanto arrasta (encaixe visivel).
    Canvas {
        id: snapCanvas
        anchors.fill: parent
        visible: opacity > 0.01
        opacity: layer.draggingUid !== "" && Config.desktopIconsSnap ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.hover
            easing.type: Motion.easeSettle } }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: Config
            function onDesktopIconSizeChanged() { snapCanvas.requestPaint() }
            function onDesktopIconSpacingChanged() { snapCanvas.requestPaint() }
        }
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.fillStyle = Design.veil(0.22)
            const cs = Icons.cols(width, layer.iconSize, layer.spacing)
            const rs = Icons.rows(height, layer.iconSize, layer.spacing)
            for (let c = 0; c < cs; c++)
                for (let r = 0; r < rs; r++) {
                    ctx.beginPath()
                    ctx.arc(Icons.cellX(c, layer.iconSize, layer.spacing)
                                + layer.cellW / 2,
                            Icons.cellY(r, layer.iconSize, layer.spacing)
                                + layer.cellH / 2,
                            2, 0, Math.PI * 2)
                    ctx.fill()
                }
        }
    }

    Repeater {
        model: Config.desktopIcons
        delegate: Item {
            id: holder
            required property var modelData
            required property int index
            readonly property bool selected: layer.selectedUid === modelData.uid
            readonly property bool missing: modelData.kind === "app"
                && (DesktopEntries.applications.values.length,
                    !DesktopEntries.byId(modelData.ref))
            readonly property real targetX: Config.desktopIconsSnap
                ? Icons.cellX(modelData.col || 0, layer.iconSize, layer.spacing)
                : (modelData.x || 0)
            readonly property real targetY: Config.desktopIconsSnap
                ? Icons.cellY(modelData.row || 0, layer.iconSize, layer.spacing)
                : (modelData.y || 0)
            property bool dragging: false
            property real dragX: 0
            property real dragY: 0
            property real pressX: 0
            property real pressY: 0
            width: layer.cellW
            height: layer.cellH
            x: dragging ? dragX : targetX
            y: dragging ? dragY : targetY
            z: dragging ? 15 : 5
            opacity: missing ? 0.55 : 1
            scale: dragging ? Motion.cardHoverScale : 1
            Behavior on x { enabled: !holder.dragging
                NumberAnimation { duration: Motion.content
                    easing.type: Motion.easeSettle } }
            Behavior on y { enabled: !holder.dragging
                NumberAnimation { duration: Motion.content
                    easing.type: Motion.easeSettle } }
            Behavior on scale { NumberAnimation { duration: Motion.hover
                easing.type: Motion.easeSettle } }

            Rectangle {
                anchors.fill: parent
                radius: Design.radiusMd
                color: holder.selected
                    ? Qt.rgba(Theme.primary.r, Theme.primary.g,
                              Theme.primary.b, 0.30)
                    : iconArea.containsMouse ? Design.veil(0.10)
                                             : "transparent"
                border.width: holder.selected ? 1 : 0
                border.color: Qt.rgba(Theme.primary.r, Theme.primary.g,
                                      Theme.primary.b, 0.55)
                Behavior on color { ColorAnimation { duration: Motion.fast
                    easing.type: Motion.easeOut } }
            }
            Item {
                id: glyphBox
                width: layer.iconSize; height: layer.iconSize
                anchors.top: parent.top; anchors.topMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                Icon {
                    anchors.centerIn: parent
                    visible: iconImg.status !== Image.Ready
                    glyph: holder.modelData.kind === "folder" ? "\uf07b"
                         : holder.modelData.kind === "file" ? "\uf15b"
                                                            : "\uf00a"
                    color: "#ffffff"
                    font.pixelSize: Math.round(layer.iconSize * 0.72)
                }
                Image {
                    id: iconImg
                    anchors.fill: parent
                    source: Quickshell.iconPath(
                        holder.modelData.icon || "",
                        holder.modelData.kind === "folder" ? "folder"
                        : holder.modelData.kind === "file"
                            ? "text-x-generic"
                            : "application-x-executable")
                    sourceSize.width: layer.iconSize * 2
                    sourceSize.height: layer.iconSize * 2
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
            }
            Label {
                id: nameLabel
                visible: layer.renamingUid !== holder.modelData.uid
                anchors.top: glyphBox.bottom; anchors.topMargin: 4
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: 4; anchors.rightMargin: 4
                text: holder.modelData.name || ""
                color: "#ffffff"
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.65)
                font.pixelSize: Design.textCaption
                font.weight: Design.weightLabel
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Rectangle {
                visible: layer.renamingUid === holder.modelData.uid
                anchors.top: glyphBox.bottom; anchors.topMargin: 2
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: 2; anchors.rightMargin: 2
                height: renameInput.height + 6
                radius: Design.radiusSm
                color: Theme.panelColor
            }
            TextInput {
                id: renameInput
                visible: layer.renamingUid === holder.modelData.uid
                anchors.top: glyphBox.bottom; anchors.topMargin: 4
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: 4; anchors.rightMargin: 4
                text: holder.modelData.name || ""
                color: Design.ink
                font.family: Config.fontFamily
                font.pixelSize: Design.textCaption
                horizontalAlignment: Text.AlignHCenter
                selectByMouse: true
                property bool cancelled: false
                onVisibleChanged: if (visible) {
                    cancelled = false
                    text = holder.modelData.name || ""
                    forceActiveFocus(); selectAll()
                }
                Keys.onReturnPressed: layer.renameCommitted(
                    holder.modelData.uid, text)
                Keys.onEnterPressed: layer.renameCommitted(
                    holder.modelData.uid, text)
                Keys.onEscapePressed: {
                    cancelled = true; layer.renamingUid = ""
                }
                onEditingFinished: if (!cancelled
                        && layer.renamingUid === holder.modelData.uid)
                    layer.renameCommitted(holder.modelData.uid, text)
            }
            MouseArea {
                id: iconArea
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true
                enabled: layer.renamingUid !== holder.modelData.uid
                onPressed: mouse => {
                    layer.selectedUid = holder.modelData.uid
                    // Coordenada da camada, nao do item: o item anda
                    // junto com o arrasto e a local encolheria o delta
                    // (mesmo padrao do arrasto de widget).
                    const p = mapToItem(layer, mouse.x, mouse.y)
                    holder.pressX = p.x; holder.pressY = p.y
                    holder.dragX = holder.x; holder.dragY = holder.y
                }
                onPositionChanged: mouse => {
                    if (!pressed || (pressedButtons & Qt.LeftButton) === 0)
                        return
                    const p = mapToItem(layer, mouse.x, mouse.y)
                    const dx = p.x - holder.pressX
                    const dy = p.y - holder.pressY
                    if (!holder.dragging
                            && Math.abs(dx) + Math.abs(dy) < 7) return
                    holder.dragging = true
                    layer.draggingUid = holder.modelData.uid
                    holder.dragX = holder.targetX + dx
                    holder.dragY = holder.targetY + dy
                }
                onReleased: mouse => {
                    if (!holder.dragging) return
                    holder.dragging = false
                    layer.draggingUid = ""
                    layer.dropped(holder.modelData.uid,
                                  holder.dragX, holder.dragY)
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        const p = mapToItem(layer, mouse.x, mouse.y)
                        layer.contextRequested(p.x, p.y,
                                               holder.modelData.uid)
                    }
                }
                onDoubleClicked: mouse => {
                    if (mouse.button === Qt.LeftButton)
                        layer.openRequested(holder.modelData.uid)
                }
            }
        }
    }
}
