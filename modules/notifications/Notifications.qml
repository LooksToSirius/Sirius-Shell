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
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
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
            icon: n.appIcon || "",
            summary: n.summary || "", body: n.body || "",
            actions: n.actions || [], notif: n,
            time: Qt.formatDateTime(new Date(), "HH:mm") }
        history = [item].concat(history).slice(0, 50)
        if (!Config.dnd) {
            const next = [item].concat(toasts)
            // O 5o toast nao some de uma vez: sai animado como os
            // outros e o timer de saida remove (teto temporario 5).
            if (next.length > 4) dismissToast(next[next.length - 1])
            toasts = next.slice(0, 5)
        }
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
        margins.top: Design.surfaceTop; margins.bottom: Design.surfaceTop
        margins.right: Design.surfaceSide; margins.left: Design.surfaceSide
        implicitWidth: Design.widthToast; implicitHeight: Math.max(1, toastCol.implicitHeight)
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
                    // Altura NAO anima: colapsar animado relayouta a
                    // coluna e redimensiona a superficie Wayland (com
                    // blur) a cada frame da saida. O card sai em
                    // fade/slide e os irmaos sobem de uma vez na
                    // remocao, quando ele ja esta invisivel.
                    width: Design.widthToast; height: toastCard.height + Design.space8
                    Component.onCompleted: entered = true
                    Timer { interval: Math.max(1, Motion.exit); running: parent.leaving
                        onTriggered: root.removeToast(parent.modelData) }
                    SiriusSurface {
                        id: toastCard
                        width: Design.widthToast
                        // Altura minima 88; corpo de ate 2 linhas nao some
                        height: Math.max(88, toastRow.implicitHeight + Design.space32)
                        radius: Design.radiusLg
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
                        Behavior on scale { NumberAnimation {
                            duration: toastMa.pressed ? Motion.press
                                : toastItem.leaving ? Motion.exit : Motion.hover
                            easing.type: Motion.easeSettle } }
                        RowLayout {
                            id: toastRow
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.top: parent.top; anchors.margins: Design.space16
                            spacing: Design.space12
                            Rectangle {
                                width: 36; height: 36; radius: Design.radiusSm
                                color: Design.surface2
                                Layout.alignment: Qt.AlignTop
                                Icon { anchors.centerIn: parent; glyph: "\uf0f3"
                                    font.pixelSize: Design.textTitle; color: Design.muted
                                    visible: toastIcon.status !== Image.Ready }
                                Image {
                                    id: toastIcon
                                    anchors.centerIn: parent; width: 24; height: 24
                                    fillMode: Image.PreserveAspectFit
                                    visible: status === Image.Ready
                                    source: modelData.icon
                                        ? Quickshell.iconPath(modelData.icon,
                                            "application-x-executable") : ""
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: Design.space4
                                Label { text: modelData.app; color: Theme.primary
                                    font.pixelSize: Design.textCaption
                                    font.weight: Design.weightStrong
                                    elide: Text.ElideRight; Layout.fillWidth: true }
                                Label { text: modelData.summary
                                    font.pixelSize: Design.textBodyLg
                                    font.weight: Design.weightLabel
                                    elide: Text.ElideRight; Layout.fillWidth: true }
                                Label { text: modelData.body; color: Design.muted
                                    font.pixelSize: Design.textSmall
                                    wrapMode: Text.WordWrap; maximumLineCount: 2
                                    elide: Text.ElideRight; Layout.fillWidth: true
                                    visible: text !== "" }
                            }
                        }
                        Timer { interval: Math.max(1, Config.notifTimeout) * 1000
                            running: Config.notifTimeout > 0 && !toastMa.containsMouse && !toastItem.leaving
                            onTriggered: root.dismissToast(modelData) }
                        MouseArea { id: toastMa; anchors.fill: parent; hoverEnabled: true
                            enabled: !toastItem.leaving
                            cursorShape: Qt.PointingHandCursor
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
        id: centerWin
        anchors.top: true; anchors.right: true
        margins.top: Design.surfaceTop; margins.right: Design.surfaceSide
        implicitWidth: Design.widthHistory
        implicitHeight: root.history.length === 0 && Config.notificationsEnabled ? 360 : 560
        // Morph de altura so com a central aberta: fechada, animar
        // implicitHeight redimensiona a superficie escondida a cada
        // frame quando o historico enche/esvazia.
        Behavior on implicitHeight { enabled: root.centerOpen
            NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
        visible: root.centerOpen || panel.opacity > 0.01
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlur ? "sirius:notifications" : "siriusnoblur:" + "sirius:notifications".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.centerOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Shortcut { sequence: "Escape"; enabled: root.centerOpen; onActivated: root.centerOpen = false }
        OutsideCatcher { active: root.centerOpen; onClicked: root.centerOpen = false }
        SiriusSurface {
            id: panel
            anchors.fill: parent
            opacity: root.centerOpen ? 1 : 0
            CloseButton { onTapped: root.centerOpen = false }
            scale: root.centerOpen ? 1
                : (root.centerEnteredOnce ? Motion.exitScale : Motion.revealScale)
            transformOrigin: Item.TopRight
            transform: Translate {
                x: root.centerOpen ? 0 : Motion.triggerShift(root.triggerX,
                    (centerWin.screen ? centerWin.screen.width : 1920) - Design.surfaceSide - Design.widthHistory / 2)
                Behavior on x { NumberAnimation {
                    duration: root.centerOpen ? Motion.enter : Motion.exit
                    easing.type: root.centerOpen ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.centerOpen ? Motion.overshoot : 0 } }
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
                anchors.fill: parent; anchors.margins: Design.panelPad; spacing: Design.space12
                RowLayout { Layout.rightMargin: 42; spacing: Design.space8
                    Label { text: I18n.tr("Notificações"); font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong; color: Design.ink }
                    Rectangle { visible: root.history.length > 0
                        width: countLabel.implicitWidth + 16; height: 22; radius: Design.radiusPill
                        color: Design.activeBg
                        Label { id: countLabel; anchors.centerIn: parent
                            text: root.history.length; font.pixelSize: Design.textCaption; font.bold: true
                            color: Theme.primary } }
                    Item { Layout.fillWidth: true }
                    Rectangle { width: dndRow.implicitWidth + 24; height: 30; radius: Design.radiusPill
                        color: Config.dnd ? Design.activeBgStrong : Design.surface2
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: dndMa.pressed ? Motion.pressScale : dndMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: dndMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                        Row { id: dndRow; anchors.centerIn: parent; spacing: Design.space6
                            Icon { glyph: Config.dnd ? "\uf1f6" : "\uf0f3"; font.pixelSize: Design.textCaption
                                color: Config.dnd ? Theme.primary : Design.muted
                                anchors.verticalCenter: parent.verticalCenter }
                            Label { text: I18n.tr("Não perturbe"); font.pixelSize: Design.textSmall
                                color: Config.dnd ? Theme.primary : Design.muted
                                font.weight: Config.dnd ? Design.weightLabel : Design.weightBody
                                anchors.verticalCenter: parent.verticalCenter } }
                        MouseArea { id: dndMa; anchors.fill: parent; hoverEnabled: true; enabled: root.centerOpen
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Config.set("dnd", !Config.dnd) } }
                }
                Label {
                    visible: !Config.notificationsEnabled
                    text: I18n.tr("Servidor da Sirius desligado (notificationsEnabled: false) pra não conflitar com o Noctalia. Ligue no settings.json quando ela substituir.")
                    color: Design.muted; font.pixelSize: Design.textSmall; wrapMode: Text.WordWrap; Layout.fillWidth: true
                }
                SiriusEmptyState {
                    visible: root.history.length === 0 && Config.notificationsEnabled
                    Layout.fillHeight: true
                    glyph: "\uf0f3"
                    text: I18n.tr("Tudo limpo por aqui")
                    subtitle: I18n.tr("Novas notificações aparecem aqui.")
                }
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; spacing: Design.space14; model: root.grouped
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
                        width: ListView.view.width; spacing: Design.space6
                        opacity: root.centerOpen ? 1 : 0
                        transform: Translate { x: root.centerOpen ? 0 : Motion.itemShift
                            Behavior on x { SequentialAnimation {
                                PauseAnimation { duration: root.centerOpen
                                    ? Math.min(index, 8) * Motion.stagger : 0 }
                                NumberAnimation { duration: root.centerOpen ? Motion.content : Motion.exit
                                    easing.type: Motion.easeSettle } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: root.centerOpen
                                ? Math.min(index, 8) * Motion.stagger : 0 }
                            NumberAnimation { duration: root.centerOpen ? Motion.content : Motion.exit
                                easing.type: Motion.easeOut } } }
                        Row { spacing: Design.space8
                            Label { text: modelData.app; color: Theme.primary; font.pixelSize: Design.textSmall; font.weight: Design.weightStrong }
                            Label { text: modelData.items.length + ""; color: Design.faint; font.pixelSize: Design.textCaption }
                            Label { text: I18n.tr("limpar"); color: Design.muted; font.pixelSize: Design.textCaption
                                MouseArea { anchors.fill: parent; enabled: root.centerOpen
                                    onClicked: root.history = root.history.filter(h => h.app !== modelData.app) } }
                        }
                        Repeater {
                            model: modelData.items
                            Rectangle {
                                required property var modelData
                                width: parent.width; height: notifCol.implicitHeight + 28; radius: Design.radiusMd; color: Design.surface1
                                Column {
                                    id: notifCol
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: Design.space14; spacing: Design.space4
                                    Row { spacing: Design.space8; width: parent.width
                                        Label { text: modelData.summary; font.pixelSize: Design.textBodyLg; font.weight: Design.weightLabel; elide: Text.ElideRight; width: parent.width - 52 }
                                        Label { text: modelData.time; color: Design.faint; font.pixelSize: Design.textCaption } }
                                    Label { text: modelData.body; color: Design.muted; font.pixelSize: Design.textSmall; lineHeight: 1.3; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight; width: parent.width }
                                    Row { spacing: Design.space8
                                        Repeater { model: modelData.actions
                                            Rectangle { required property var modelData
                                                width: actLabel.implicitWidth + 20; height: 26; radius: Design.radiusPill
                                                color: actMa.containsMouse ? Design.surface3 : Design.surface2
                                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                                scale: actMa.pressed ? Motion.pressScale
                                                    : actMa.containsMouse ? Motion.hoverScale : 1
                                                Behavior on scale { NumberAnimation { duration: actMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                                                Label { id: actLabel; anchors.centerIn: parent; text: modelData.text || modelData.identifier || I18n.tr("ação"); font.pixelSize: Design.textCaption }
                                                MouseArea { id: actMa; anchors.fill: parent; hoverEnabled: true; enabled: root.centerOpen; onClicked: modelData.invoke() } } } }
                                }
                            }
                        }
                    }
                }
                RowLayout { visible: root.history.length > 0; Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Rectangle { width: clearLabel.implicitWidth + 28; height: 34; radius: Design.radiusPill
                        color: clearMa.containsMouse ? Design.activeBgStrong : Design.activeBg
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: clearMa.pressed ? Motion.pressScale : clearMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: clearMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                        Label { id: clearLabel; anchors.centerIn: parent
                            text: I18n.tr("Limpar tudo"); color: Theme.primary
                            font.pixelSize: Design.textSmall; font.weight: Design.weightLabel }
                        MouseArea { id: clearMa; anchors.fill: parent; hoverEnabled: true; enabled: root.centerOpen
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.history = [] } } }
            }
        }
    }
}
