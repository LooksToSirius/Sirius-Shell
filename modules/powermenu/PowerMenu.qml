import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"
// Menu de sessao (L6): faixa centrada abaixo da barra, tiles grandes
// agrupados por risco — Bloquear/Suspender neutros a esquerda, vao +
// filete, Sair/Reiniciar/Desligar danger a direita. Comandos, IPC e
// gatilho identicos aos da lista antiga; selecao inicial e Bloquear.
PanelWindow {
    id: root
    property bool open: false
    // Multi-monitor: abre na tela ativa registrada em Screens.
    property var screenOverride: null
    screen: screenOverride
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property bool enteredOnce: false
    property int selected: 0
    onOpenChanged: if (open) { enteredOnce = true; selected = 0 }
    // Mapeada mesmo fechada, mascara vazia (ver Panel.qml).
    visible: true
    Item { id: dragMask; anchors.fill: parent }
    mask: Region { item: mover.dragging ? dragMask
        : root.open || panel.opacity > 0.01 ? panel : null }
    anchors.top: true; anchors.left: true
    readonly property real anchoredX: Math.max(Design.surfaceSide,
        ((root.screen ? root.screen.width : 1920) - menuW) / 2)
    readonly property real anchoredY: Design.surfaceTop
    // Arrasto em superficie fixa tela-cheia (ver MenuMover).
    margins.top: mover.dragging ? 0 : mover.posY
    margins.left: mover.dragging ? 0 : mover.posX
    readonly property real menuW: Math.min(Design.widthPower,
        (root.screen ? root.screen.width : 1920) - Design.space24 * 2)
    readonly property real menuH: 196
    implicitWidth: mover.dragging
        ? (root.screen ? root.screen.width : 1920) : menuW
    implicitHeight: mover.dragging
        ? (root.screen ? root.screen.height : 1080) : menuH
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive ? "sirius:powermenu" : "siriusnoblur:" + "sirius:powermenu".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    KeyboardScope { id: keyboardScope; active: root.open
        targetItem: panel }
    Shortcut { sequence: "Tab"; enabled: root.open
        onActivated: keyboardScope.move(1) }
    Shortcut { sequence: "Shift+Tab"; enabled: root.open
        onActivated: keyboardScope.move(-1) }
    Shortcut { sequence: "Left"; enabled: root.open
        onActivated: root.selected = Math.max(0, root.selected - 1) }
    Shortcut { sequence: "Right"; enabled: root.open
        onActivated: root.selected = Math.min(4, root.selected + 1) }
    Shortcut { sequence: "Return"; enabled: root.open
        onActivated: root.runSelected() }
    Shortcut { sequence: "Enter"; enabled: root.open
        onActivated: root.runSelected() }
    OutsideCatcher { active: root.open; onClicked: root.open = false }
    function toggle() { open = !open }
    readonly property var entries: [
        { glyph: "\uf023", title: I18n.tr("Bloquear"), danger: false,
          cmd: ["qs", "-c", "sirius-shell", "ipc", "call", "sirius-lock", "lock"] },
        { glyph: "\uf186", title: I18n.tr("Suspender"), danger: false,
          cmd: ["systemctl", "suspend"] },
        { glyph: "\uf08b", title: I18n.tr("Sair"), danger: true,
          cmd: ["python3", Quickshell.shellDir + "/scripts/hypr.py",
                "dispatch", "hl.dsp.exit()"] },
        { glyph: "\uf021", title: I18n.tr("Reiniciar"), danger: true,
          cmd: ["systemctl", "reboot"] },
        { glyph: "\uf011", title: I18n.tr("Desligar"), danger: true,
          cmd: ["systemctl", "poweroff"] }
    ]
    function runSelected() {
        const e = entries[selected]
        if (!e) return
        if (selected >= 2) Sounds.play("desktop-logout")
        root.open = false
        Quickshell.execDetached(e.cmd)
    }
    component Entry: Rectangle {
        property string glyph: ""; property string title: ""; property var cmd: []
        property int entryIndex: 0
        property bool danger: false
        readonly property bool isSel: root.selected === entryIndex
        width: 112; height: 116; radius: Design.radiusLg
        color: isSel || hover.containsMouse
            ? (danger ? Qt.rgba(Design.danger.r, Design.danger.g, Design.danger.b, 0.14)
                      : Design.activeBg)
            : Design.surface1
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        // Filete de foco neutro no selecionado (nao e borda colorida)
        border.width: isSel ? 1 : 0
        border.color: Design.focusRing
        opacity: root.open ? 1 : 0
        scale: hover.pressed ? Motion.cardPressScale : 1
        transform: Translate { y: root.open ? 0 : Motion.itemShift
            Behavior on y { SequentialAnimation {
                PauseAnimation { duration: root.open ? Math.min(entryIndex, 7) * Motion.stagger : 0 }
                NumberAnimation { duration: root.open ? Motion.content : Motion.exit; easing.type: Motion.easeSettle } } } }
        Behavior on opacity { SequentialAnimation {
            PauseAnimation { duration: root.open ? Math.min(entryIndex, 7) * Motion.stagger : 0 }
            NumberAnimation { duration: root.open ? Motion.content : Motion.exit; easing.type: Motion.easeOut } } }
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        ColumnLayout {
            anchors.centerIn: parent; spacing: Design.space10
            Rectangle { width: 48; height: 48; radius: Design.radiusPill
                Layout.alignment: Qt.AlignHCenter
                color: parent.parent.danger
                    ? Qt.rgba(Design.danger.r, Design.danger.g, Design.danger.b, 0.16)
                    : Design.surface2
                Icon { anchors.centerIn: parent; glyph: parent.parent.parent.glyph
                    font.pixelSize: Design.iconXl
                    color: parent.parent.parent.danger ? Design.danger : Design.ink } }
            Label { Layout.alignment: Qt.AlignHCenter
                text: parent.parent.title; font.pixelSize: Design.textBody
                // Desligar (ultimo) e o unico DemiBold: peso por risco
                font.weight: parent.parent.entryIndex === 4
                    ? Design.weightStrong : Design.weightLabel
                color: parent.parent.danger ? Design.danger : Design.ink }
        }
        MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.selected = parent.entryIndex
            onClicked: { root.open = false; Quickshell.execDetached(parent.cmd) } }
    }
    MorphSurface {
        id: panel
        surfaceName: "powermenu"
        open: root.open; enteredOnce: root.enteredOnce
        triggerX: root.triggerX
        originX: mover.posX; originY: mover.posY
        targetWidth: root.menuW; targetHeight: root.menuH
        dragLift: mover.lift; dragTilt: mover.tilt
        dragActive: mover.dragging
        dragOffsetX: mover.dragging ? mover.posX : 0
        dragOffsetY: mover.dragging ? mover.posY : 0
        MenuMover {
            id: mover; z: 20
            anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
            menuKey: "power"
            anchoredX: root.anchoredX; anchoredY: root.anchoredY
            menuW: root.menuW; menuH: root.menuH
            screenW: root.screen ? root.screen.width : 1920
            screenH: root.screen ? root.screen.height : 1080
            monitor: root.screen ? root.screen.name : ""
            screenX: root.screen ? root.screen.x : 0
            screenY: root.screen ? root.screen.y : 0
            active: root.open
        }
        CloseButton { onTapped: root.open = false }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: Design.panelPad; spacing: Design.space14
            opacity: panel.reveal
            transform: Translate { y: (1 - panel.reveal) * Motion.itemShift }
            Label { text: I18n.tr("Sessão"); font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong
                color: Design.ink; Layout.rightMargin: 42 }
            // 5x112 + gaps 10 + vao de risco 25 (12+filete+12) = 615,
            // dentro dos 620 uteis do card de 660.
            Row {
                Layout.alignment: Qt.AlignHCenter; spacing: 0
                Entry { glyph: root.entries[0].glyph; entryIndex: 0
                    title: root.entries[0].title; cmd: root.entries[0].cmd }
                Item { width: 10; height: 1 }
                Entry { glyph: root.entries[1].glyph; entryIndex: 1
                    title: root.entries[1].title; cmd: root.entries[1].cmd }
                Item { width: 12; height: 1 }
                Rectangle { width: 1; height: 84; y: 16; color: Design.hairline }
                Item { width: 12; height: 1 }
                Entry { glyph: root.entries[2].glyph; entryIndex: 2; danger: true
                    title: root.entries[2].title; cmd: root.entries[2].cmd }
                Item { width: 10; height: 1 }
                Entry { glyph: root.entries[3].glyph; entryIndex: 3; danger: true
                    title: root.entries[3].title; cmd: root.entries[3].cmd }
                Item { width: 10; height: 1 }
                Entry { glyph: root.entries[4].glyph; entryIndex: 4; danger: true
                    title: root.entries[4].title; cmd: root.entries[4].cmd }
            }
        }
    }
}
