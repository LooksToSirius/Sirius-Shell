import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../theme"
import "../../config"
import "../../services"
import "../../components"

// Lockscreen da Sirius: WlSessionLock + PAM (config "login").
// Seguranca de teste:
//  - IPC "preview": mostra a UI numa PanelWindow fullscreen SEM travar.
//  - IPC "test": trava de verdade mas destrava sozinho em 30s.
//  - IPC "lock": trava de verdade (so quando substituir o Noctalia).
Scope {
    id: root
    property string password: ""
    property string status: ""
    property bool testMode: false
    property bool preview: false
    property int failedAttempts: 0

    function lock() { testMode = false; sessionLock.locked = true }
    function test() { testMode = true; sessionLock.locked = true }
    function unlock() { pam.abort(); password = ""; status = ""; sessionLock.locked = false }
    function submit() { if (password.length) pam.start() }

    Timer {
        interval: 30000
        running: sessionLock.locked && root.testMode
        onTriggered: root.unlock()
    }

    PamContext {
        id: pam
        config: "login"
        onPamMessage: if (responseRequired) respond(root.password)
        onCompleted: result => {
            if (result === PamResult.Success) root.unlock()
            else { root.status = I18n.tr("Senha incorreta"); root.password = ""; root.failedAttempts++ }
        }
        onError: error => { root.status = I18n.tr("Erro de autenticação"); root.password = ""; root.failedAttempts++ }
    }

    IpcHandler {
        target: "sirius-lock"
        function lock(): void { root.lock() }
        function test(): void { root.test() }
        function preview(): void { root.preview = !root.preview }
    }

    component LockContent: Item {
        id: content
        property bool entered: false
        Component.onCompleted: entered = true
        Image {
            anchors.fill: parent
            source: Wallpaper.current ? "file://" + Wallpaper.current : ""
            fillMode: Image.PreserveAspectCrop
            opacity: content.entered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.slow; easing.type: Motion.easeOut } }
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 64 }
        }
        Rectangle { anchors.fill: parent; color: Theme.scrim
            opacity: content.entered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.slow; easing.type: Motion.easeOut } } }
        SystemClock { id: clock; precision: SystemClock.Minutes }
        Column {
            anchors.centerIn: parent; width: 420; spacing: 14
            opacity: content.entered ? 1 : 0
            scale: content.entered ? 1 : Motion.revealScale
            transform: [
                Translate { id: entranceShift; y: content.entered ? 0 : Motion.revealShift
                    Behavior on y { NumberAnimation { duration: Motion.slow
                        easing.type: Motion.easeReveal; easing.overshoot: Motion.overshoot } } },
                Translate { id: shakeShift }
            ]
            Behavior on opacity { NumberAnimation { duration: Motion.slow; easing.type: Motion.easeOut } }
            Behavior on scale { NumberAnimation { duration: Motion.slow
                easing.type: Motion.easeReveal; easing.overshoot: Motion.overshoot } }
            Connections {
                target: root
                function onFailedAttemptsChanged() {
                    if (Motion.style === "desligada" || Motion.style === "minimalista") return
                    shakeAnim.restart()
                }
            }
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: shakeShift; property: "x"; to: -10
                    duration: Motion.press; easing.type: Motion.easeExit }
                NumberAnimation { target: shakeShift; property: "x"; to: 8
                    duration: Motion.hover; easing.type: Motion.easeSettle }
                NumberAnimation { target: shakeShift; property: "x"; to: -5
                    duration: Motion.hover; easing.type: Motion.easeSettle }
                NumberAnimation { target: shakeShift; property: "x"; to: 0
                    duration: Motion.hover; easing.type: Motion.easeSettle }
            }
            Label {
                width: 420; height: 110; horizontalAlignment: Text.AlignHCenter
                text: Qt.formatTime(clock.date, "HH:mm")
                font.pixelSize: 96; font.weight: Font.Light; color: Design.ink
            }
            Label {
                width: 420; height: 24; horizontalAlignment: Text.AlignHCenter
                text: I18n.dateString(clock.date)
                font.pixelSize: 16; color: Design.muted
            }
            Item { width: 1; height: 18 }
            Rectangle {
                x: 40; width: 340; height: 300; radius: Design.radiusXl; color: Theme.panelColor
                ColumnLayout {
                    anchors.centerIn: parent; width: 260; spacing: 12
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 88; height: 88
                        Image {
                            anchors.fill: parent
                            source: "file://" + Quickshell.env("HOME") + "/.face.jpg"
                            sourceSize: Qt.size(176, 176)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            layer.enabled: true
                            layer.smooth: true
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: mask }
                        }
                        Item { id: mask; width: 88; height: 88; layer.enabled: true; visible: false
                            Rectangle { anchors.fill: parent; radius: 44; color: "white" } }
                    }
                    Label { Layout.alignment: Qt.AlignHCenter; text: "LooksToSirius"; font.pixelSize: 17; color: Design.ink }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 250; height: 44; radius: 22; color: Design.surface2
                        TextInput {
                            id: input
                            anchors.fill: parent; anchors.margins: 14
                            echoMode: TextInput.Password
                            color: Design.ink; font.family: Config.fontFamily; font.pixelSize: 14
                            horizontalAlignment: TextInput.AlignHCenter
                            text: root.password
                            onTextChanged: root.password = text
                            onAccepted: root.submit()
                            Component.onCompleted: forceActiveFocus()
                        }
                        Label {
                            anchors.centerIn: parent; visible: opacity > 0.01
                            opacity: !input.text ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                            text: I18n.tr("Senha"); color: Design.muted; font.pixelSize: 13
                        }
                    }
                    Label { Layout.alignment: Qt.AlignHCenter; text: root.status; color: Theme.error; font.pixelSize: 12
                        opacity: root.status.length > 0 ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                }
            }
        }
        Row {
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 24; spacing: 10
            opacity: content.entered ? 1 : 0
            transform: Translate { y: content.entered ? 0 : -Motion.revealShift
                Behavior on y { SequentialAnimation {
                    PauseAnimation { duration: Motion.stagger * 2 }
                    NumberAnimation { duration: Motion.slow; easing.type: Motion.easeReveal
                        easing.overshoot: Motion.overshoot } } } }
            Behavior on opacity { SequentialAnimation {
                PauseAnimation { duration: Motion.stagger * 2 }
                NumberAnimation { duration: Motion.slow; easing.type: Motion.easeOut } } }
            Repeater {
                model: [["\uf186", ["systemctl","suspend"]], ["\uf021", ["systemctl","reboot"]], ["\uf011", ["systemctl","poweroff"]]]
                Rectangle {
                    width: 42; height: 42; radius: 21
                    color: powerMa.containsMouse ? Design.surface3 : Theme.panelColor
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: powerMa.pressed ? Motion.pressScale
                        : powerMa.containsMouse ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    Icon { anchors.centerIn: parent; glyph: modelData[0] }
                    MouseArea { id: powerMa; anchors.fill: parent; hoverEnabled: true
                        onClicked: Quickshell.execDetached(modelData[1]) }
                }
            }
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: false
        WlSessionLockSurface {
            color: Theme.background
            LockContent { anchors.fill: parent }
        }
    }

    // Preview sem travar: mesma UI em PanelWindow fullscreen.
    PanelWindow {
        visible: root.preview
        anchors.top: true; anchors.bottom: true; anchors.left: true; anchors.right: true
        color: "transparent"; exclusionMode: ExclusionMode.Ignore; implicitWidth: 1920; implicitHeight: 1080
        WlrLayershell.namespace: "sirius:lock-preview"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        LockContent { anchors.fill: parent }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: root.preview = false }
    }
}
