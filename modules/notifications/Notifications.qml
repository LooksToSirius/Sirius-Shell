import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
// Passo 5: toasts topo-direito + central agrupada por app com acoes.
// O NotificationServer so registra com notificationsEnabled=true no
// settings.json; padrao false pra nao roubar o servidor do Noctalia.
Item {
    id: root
    property bool centerOpen: false
    property bool centerEnteredOnce: false
    onCenterOpenChanged: if (centerOpen) centerEnteredOnce = true
    property var history: []   // {app, summary, body, actions, notif, time}
    property var toasts: []
    property var leavingToasts: []
    property int nextToastId: 1
    function dismissToast(item) {
        if (!item || leavingToasts.includes(item.uid)) return
        leavingToasts = leavingToasts.concat([item.uid])
    }
    function removeToast(item) {
        toasts = toasts.filter(t => t !== item)
        leavingToasts = leavingToasts.filter(uid => uid !== item.uid)
    }
    function toggleCenter() { centerOpen = !centerOpen }
    // Historico agrupado por app: [{app, items:[...]}] na ordem do mais recente
    readonly property var grouped: {
        const groups = []; const byApp = {}
        for (const item of history) {
            if (!byApp[item.app]) { byApp[item.app] = { app: item.app, items: [] }; groups.push(byApp[item.app]) }
            byApp[item.app].items.push(item)
        }
        return groups
    }
    IpcHandler {
        target: "sirius-notifications"
        function toggle(): void { root.toggleCenter() }
        function test(summary: string): void {
            root.push({ appName: "Sirius", summary: summary, body: I18n.tr("teste de toast/central"), actions: [] })
        }
    }
    function push(n) {
        const item = { uid: nextToastId++, app: n.appName || "app",
            summary: n.summary || "", body: n.body || "",
            actions: n.actions || [], notif: n,
            time: Qt.formatDateTime(new Date(), "HH:mm") }
        history = [item].concat(history).slice(0, 50)
        if (!Config.dnd) toasts = [item].concat(toasts).slice(0, 4)
    }
    Loader {
        active: Config.notificationsEnabled
        sourceComponent: NotificationServer {
            keepOnReload: false
            actionsSupported: true
            bodySupported: true
            imageSupported: true
            onNotification: n => { n.tracked = true; root.push(n) }
        }
    }
    // Toasts
    PanelWindow {
        anchors.top: Config.notifPosition.startsWith("top")
        anchors.bottom: !Config.notifPosition.startsWith("top")
        anchors.right: Config.notifPosition.endsWith("right")
        anchors.left: !Config.notifPosition.endsWith("right")
        margins.top: 72; margins.bottom: 72
        margins.right: 12; margins.left: 12
        implicitWidth: 384; implicitHeight: Math.max(1, toastCol.implicitHeight)
        visible: root.toasts.length > 0
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlur ? "sirius:toasts" : "siriusnoblur:" + "sirius:toasts".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        Column {
            id: toastCol; width: parent.width; spacing: 0
            Repeater {
                model: root.toasts
                Item {
                    id: toastItem
                    required property var modelData
                    required property int index
                    readonly property bool leaving: root.leavingToasts.includes(modelData.uid)
                    property bool entered: false
                    width: 384; height: leaving ? 0 : 96
                    Behavior on height { NumberAnimation { duration: Motion.exit
                        easing.type: Motion.easeExit } }
                    Component.onCompleted: entered = true
                    Timer { interval: Math.max(1, Motion.exit); running: parent.leaving
                        onTriggered: root.removeToast(parent.modelData) }
                    Rectangle {
                        width: 384; height: 88; radius: Design.radiusLg; color: Theme.panelColor
                        opacity: parent.entered && !parent.leaving ? 1 : 0
                        scale: toastMa.pressed ? Motion.rowPressScale
                            : toastItem.entered && !toastItem.leaving ? 1 : Motion.exitScale
                        transform: Translate {
                            x: toastItem.entered && !toastItem.leaving ? 0 : Motion.toastShift
                            Behavior on x { SequentialAnimation {
                                PauseAnimation { duration: toastItem.entered && !toastItem.leaving
                                    ? Math.min(toastItem.index, 3) * Motion.stagger : 0 }
                                NumberAnimation {
                                    duration: toastItem.leaving ? Motion.exit : Motion.enter
                                    easing.type: toastItem.leaving ? Motion.easeExit : Motion.easeReveal
                                    easing.overshoot: toastItem.leaving ? 0 : Motion.overshoot } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: toastItem.entered && !toastItem.leaving
                                ? Math.min(toastItem.index, 3) * Motion.stagger : 0 }
                            NumberAnimation {
                                duration: toastItem.leaving ? Motion.exit : Motion.enter
                                easing.type: toastItem.leaving ? Motion.easeExit : Motion.easeOut } } }
                        Behavior on scale { NumberAnimation { duration: Motion.hover
                            easing.type: Motion.easeSettle } }
                        Column {
                            anchors.fill: parent; anchors.margins: 16; spacing: 4
                            Label { text: modelData.app; color: Theme.primary; font.pixelSize: 11; font.bold: true }
                            Label { text: modelData.summary; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight; width: 352 }
                            Label { text: modelData.body; color: Design.muted; font.pixelSize: 12; elide: Text.ElideRight; width: 352 }
                        }
                        Timer { interval: Math.max(1, Config.notifTimeout) * 1000
                            running: Config.notifTimeout > 0 && !toastMa.containsMouse && !toastItem.leaving
                            onTriggered: root.dismissToast(modelData) }
                        MouseArea { id: toastMa; anchors.fill: parent; hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => { if (mouse.button === Qt.RightButton) root.centerOpen = true
                                root.dismissToast(modelData) } }
                    }
                }
            }
        }
    }
    // Central
    PanelWindow {
        anchors.top: true; anchors.right: true
        margins.top: 64; margins.right: 12
        implicitWidth: 440
        implicitHeight: root.history.length === 0 && Config.notificationsEnabled ? 360 : 560
        Behavior on implicitHeight { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
        visible: root.centerOpen || panel.opacity > 0.01
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlur ? "sirius:notifications" : "siriusnoblur:" + "sirius:notifications".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.centerOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Shortcut { sequence: "Escape"; enabled: root.centerOpen; onActivated: root.centerOpen = false }
        OutsideCatcher { active: root.centerOpen; onClicked: root.centerOpen = false }
        Rectangle {
            id: panel
            anchors.fill: parent; radius: Config.panelRadius; color: Theme.panelColor
            opacity: root.centerOpen ? 1 : 0
            CloseButton { onTapped: root.centerOpen = false }
            scale: root.centerOpen ? 1
                : (root.centerEnteredOnce ? Motion.exitScale : Motion.revealScale)
            transformOrigin: Item.TopRight
            transform: Translate {
                y: root.centerOpen ? 0
                    : (root.centerEnteredOnce ? Motion.exitShift : Motion.revealShift)
                Behavior on y { NumberAnimation {
                    duration: root.centerOpen ? Motion.enter : Motion.exit
                    easing.type: root.centerOpen ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.centerOpen ? Motion.overshoot : 0 } } }
            Behavior on opacity { NumberAnimation {
                duration: root.centerOpen ? Motion.enter : Motion.exit
                easing.type: root.centerOpen ? Motion.easeOut : Motion.easeExit } }
            Behavior on scale { NumberAnimation {
                duration: root.centerOpen ? Motion.enter : Motion.exit
                easing.type: root.centerOpen ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.centerOpen ? Motion.overshoot : 0 } }
            ColumnLayout {
                anchors.fill: parent; anchors.margins: Design.panelPad; spacing: 12
                RowLayout { Layout.rightMargin: 42; spacing: 8
                    Label { text: I18n.tr("Notificações"); font.pixelSize: 17; font.bold: true; color: Design.ink }
                    Rectangle { visible: root.history.length > 0
                        width: countLabel.implicitWidth + 16; height: 22; radius: 11
                        color: Design.activeBg
                        Label { id: countLabel; anchors.centerIn: parent
                            text: root.history.length; font.pixelSize: 11; font.bold: true
                            color: Theme.primary } }
                    Item { Layout.fillWidth: true }
                    Rectangle { width: dndRow.implicitWidth + 24; height: 30; radius: 15
                        color: Config.dnd ? Design.activeBgStrong : Design.surface2
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: dndMa.pressed ? Motion.pressScale : dndMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                        Row { id: dndRow; anchors.centerIn: parent; spacing: 6
                            Icon { glyph: Config.dnd ? "\uf1f6" : "\uf0f3"; font.pixelSize: 11
                                color: Config.dnd ? Theme.primary : Design.muted
                                anchors.verticalCenter: parent.verticalCenter }
                            Label { text: I18n.tr("Não perturbe"); font.pixelSize: 12
                                color: Config.dnd ? Theme.primary : Design.muted
                                font.weight: Config.dnd ? Font.Medium : Font.Normal
                                anchors.verticalCenter: parent.verticalCenter } }
                        MouseArea { id: dndMa; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Config.set("dnd", !Config.dnd) } }
                }
                Label {
                    visible: !Config.notificationsEnabled
                    text: I18n.tr("Servidor da Sirius desligado (notificationsEnabled: false) pra não conflitar com o Noctalia. Ligue no settings.json quando ela substituir.")
                    color: Design.muted; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true
                }
                ColumnLayout {
                    visible: root.history.length === 0 && Config.notificationsEnabled
                    Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8
                    Item { Layout.fillHeight: true }
                    Rectangle { Layout.alignment: Qt.AlignHCenter
                        width: 72; height: 72; radius: 36; color: Design.surface1
                        Icon { anchors.centerIn: parent; glyph: "\uf0f3"
                            font.pixelSize: 26; color: Design.faint } }
                    Label { Layout.alignment: Qt.AlignHCenter
                        text: I18n.tr("Tudo limpo por aqui")
                        font.pixelSize: 15; font.weight: Font.Medium; color: Design.ink }
                    Label { Layout.alignment: Qt.AlignHCenter
                        text: I18n.tr("Novas notificações aparecem aqui.")
                        font.pixelSize: 12; color: Design.muted }
                    Item { Layout.fillHeight: true }
                }
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; spacing: 14; model: root.grouped
                    add: Transition { ParallelAnimation {
                        NumberAnimation { property: "opacity"; from: 0; to: 1
                            duration: Motion.content; easing.type: Motion.easeOut }
                        NumberAnimation { property: "scale"; from: Motion.exitScale; to: 1
                            duration: Motion.content; easing.type: Motion.easeSettle } } }
                    remove: Transition { ParallelAnimation {
                        NumberAnimation { property: "opacity"; to: 0
                            duration: Motion.exit; easing.type: Motion.easeExit }
                        NumberAnimation { property: "scale"; to: Motion.exitScale
                            duration: Motion.exit; easing.type: Motion.easeExit } } }
                    displaced: Transition { NumberAnimation { property: "y"
                        duration: Motion.content; easing.type: Motion.easeSettle } }
                    delegate: Column {
                        required property var modelData
                        required property int index
                        width: ListView.view.width; spacing: 6
                        opacity: root.centerOpen ? 1 : 0
                        transform: Translate { x: root.centerOpen ? 0 : Motion.itemShift
                            Behavior on x { SequentialAnimation {
                                PauseAnimation { duration: root.centerOpen
                                    ? Math.min(index, 8) * Motion.stagger : 0 }
                                NumberAnimation { duration: Motion.content
                                    easing.type: Motion.easeSettle } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: root.centerOpen
                                ? Math.min(index, 8) * Motion.stagger : 0 }
                            NumberAnimation { duration: Motion.content
                                easing.type: Motion.easeOut } } }
                        Row { spacing: 8
                            Label { text: modelData.app; color: Theme.primary; font.pixelSize: 12; font.bold: true }
                            Label { text: modelData.items.length + ""; color: Design.faint; font.pixelSize: 11 }
                            Label { text: I18n.tr("limpar"); color: Design.muted; font.pixelSize: 11
                                MouseArea { anchors.fill: parent
                                    onClicked: root.history = root.history.filter(h => h.app !== modelData.app) } }
                        }
                        Repeater {
                            model: modelData.items
                            Rectangle {
                                required property var modelData
                                width: parent.width; height: notifCol.implicitHeight + 28; radius: Design.radiusMd; color: Design.surface1
                                Column {
                                    id: notifCol
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14; spacing: 4
                                    Row { spacing: 8; width: parent.width
                                        Label { text: modelData.summary; font.pixelSize: 14; font.weight: Font.Medium; elide: Text.ElideRight; width: parent.width - 52 }
                                        Label { text: modelData.time; color: Design.faint; font.pixelSize: 11 } }
                                    Label { text: modelData.body; color: Design.muted; font.pixelSize: 12; lineHeight: 1.3; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight; width: parent.width }
                                    Row { spacing: 8
                                        Repeater { model: modelData.actions
                                            Rectangle { required property var modelData
                                                width: actLabel.implicitWidth + 20; height: 26; radius: Design.radiusPill
                                                color: actMa.containsMouse ? Design.surface3 : Design.surface2
                                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                                scale: actMa.pressed ? Motion.pressScale
                                                    : actMa.containsMouse ? Motion.hoverScale : 1
                                                Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                                Label { id: actLabel; anchors.centerIn: parent; text: modelData.text || modelData.identifier || I18n.tr("ação"); font.pixelSize: 11 }
                                                MouseArea { id: actMa; anchors.fill: parent; hoverEnabled: true; onClicked: modelData.invoke() } } } }
                                }
                            }
                        }
                    }
                }
                RowLayout { visible: root.history.length > 0; Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Rectangle { width: clearLabel.implicitWidth + 28; height: 34; radius: 17
                        color: clearMa.containsMouse ? Design.activeBgStrong : Design.activeBg
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: clearMa.pressed ? Motion.pressScale : clearMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                        Label { id: clearLabel; anchors.centerIn: parent
                            text: I18n.tr("Limpar tudo"); color: Theme.primary
                            font.pixelSize: 12; font.weight: Font.Medium }
                        MouseArea { id: clearMa; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.history = [] } } }
            }
        }
    }
}
