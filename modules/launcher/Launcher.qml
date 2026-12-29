import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
// Launcher: somente apps + calculadora + comandos (prefixo >). Sem plugins.
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    onOpenChanged: if (open) enteredOnce = true
    visible: open || panel.opacity > 0.01
    anchors.top: true
    margins.top: Design.surfaceTop
    implicitWidth: Math.min(Design.widthLauncher,
        (root.screen ? root.screen.width : 1920) - Design.space24)
    // Altura fixa 680x580 (L4): grade e lista ocupam a mesma janela,
    // filtrar nao faz a altura pular; conteudo rola dentro.
    implicitHeight: Math.min(580,
        (root.screen ? root.screen.height : 1080) - Design.surfaceTop - Design.space24)
    readonly property bool gridMode: query.text.trim() === ""
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property int selected: 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:launcher" : "siriusnoblur:" + "sirius:launcher".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    OutsideCatcher { active: root.open; onClicked: root.open = false }
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    function toggle() { open = !open; if (open) { query.text = ""; selected = 0; query.forceActiveFocus() } }
    readonly property string q: query.text.trim().toLowerCase()
    readonly property bool isCalc: /^[0-9+\-*/().\s%]+$/.test(query.text.trim()) && /[+\-*/%]/.test(query.text)
    readonly property string calcResult: {
        if (!isCalc) return ""
        try { const v = Function('"use strict"; return (' + query.text + ')')(); return isFinite(v) ? "= " + v : "" } catch(e) { return "" }
    }
    // Só aplicativos de verdade que o Rafael usa: fora plugins, demos/testes,
    // standalone de áudio e utilitários obscuros de sistema (rodam via > comando).
    function isRealApp(a) {
        if (!a || a.noDisplay || !a.name) return false
        const id = (a.id || "").toLowerCase()
        const hay = (id + " " + a.name + " " + (a.genericName || "") + " " + (a.comment || "")).toLowerCase()
        // Apps reais sempre visíveis, mesmo com categoria de áudio/console.
        const keep = ["firefox", "kitty", "spotify", "waveform", "ardour",
            "nautilus", "mpv", "discord", "steam", "pcsx2", "obsproject",
            "micro", "neovim", "noctalia", "kdeconnect.app"]
        // Helper/daemon/indicador nunca entra, nem se o id casar com
        // o keep (ex.: indicador do KDE Connect voltando ao launcher).
        if (/(handler|daemon|indicator|indicador|url-launcher|url launcher)/.test(hay)) return false
        if (keep.some(k => id.includes(k))) return true
        if (hay.includes("plugin")) return false
        // Demos e testes gráficos.
        if (/(vulkan|vkcube|cube|demo|test utility|benchmark)/.test(hay)) return false
        // Utilitários obscuros / duplicados do que a shell já faz.
        const hide = ["btop", "htop", "khal", "cmake", "cups", "system-config-printer",
            "qt6ct", "pwvucontrol", "pavucontrol", "kdeconnect.sms", "puredata",
            "geonkick", "guitarix", "qtractor", "songrec", "qv4l2", "qvidcap"]
        if (hide.some(k => id.includes(k) || hay.includes(k))) return false
        const cats = a.categories || []
        // Standalone de áudio: só categorias de áudio/música (+ toolkit neutro).
        const audioish = ["AudioVideo", "Audio", "AudioVideoEditing", "Music",
            "Sequencer", "Recorder", "Mixer", "Midi", "X-MIDI", "X-Jack",
            "X-Multitrack", "X-Alsa", "GTK", "Qt", "GNOME", "KDE"]
        if (cats.length > 0 && cats.every(c => audioish.includes(c))) return false
        // Ferramenta só de console não é app de launcher (exceções no keep).
        if (cats.includes("ConsoleOnly")) return false
        return true
    }
    // Lista completa (sem corte): quem limita a altura e a ListView rolavel.
    readonly property var results: {
        if (q.startsWith(">") || isCalc) return []
        const apps = DesktopEntries.applications.values.filter(a => root.isRealApp(a))
            .sort((a, b) => a.name.localeCompare(b.name))
        if (q === "") return apps
        return apps.filter(a => (a.name + " " + (a.genericName || "") + " "
            + (a.comment || "") + " " + ((a.keywords || []).join(" ")))
            .toLowerCase().includes(q))
    }
    onSelectedChanged: {
        if (gridMode && grid.count > 0)
            grid.positionViewAtIndex(Math.min(selected, grid.count - 1), GridView.Contain)
        else if (list.count > 0)
            list.positionViewAtIndex(Math.min(selected, list.count - 1), ListView.Contain)
    }
    SiriusSurface {
        anchors.fill: parent
        id: panel
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
        transformOrigin: Item.Top
        transform: Translate {
            x: root.open ? 0 : Motion.triggerShift(root.triggerX,
                (root.screen ? root.screen.width : 1920) / 2)
            y: root.open ? 0 : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
            Behavior on x { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } }
            Behavior on y { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } } }
        Behavior on opacity { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        Behavior on scale { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } }
        CloseButton { onTapped: root.open = false }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: Design.panelPad; spacing: Design.space12
            Rectangle {
                Layout.fillWidth: true; Layout.rightMargin: 42; height: 52
                radius: Design.radiusMd; color: Design.inset
                Icon {
                    anchors.left: parent.left; anchors.leftMargin: Design.space16
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "\uf002"; color: Design.muted; font.pixelSize: Design.textTitleLg
                }
                TextInput {
                    id: query
                    anchors.fill: parent; anchors.leftMargin: 46; anchors.rightMargin: Design.space16
                    verticalAlignment: TextInput.AlignVCenter
                    color: Design.ink; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: Design.textTitleLg
                    onAccepted: {
                        if (root.calcResult !== "") { Quickshell.execDetached(["wl-copy", root.calcResult.slice(2)]); root.open = false; return }
                        if (text.trim().startsWith(">")) {
                            Quickshell.execDetached(["sh", "-c", text.trim().slice(1).trim()])
                            root.open = false; return
                        }
                        const r = root.results[Math.min(root.selected, root.results.length - 1)]
                        if (r) { Config.launchApp(r); root.open = false }
                    }
                    Keys.onEscapePressed: root.open = false
                    // Grade: setas +-1/+-5, PgUp/PgDn +-20. Lista
                    // (digitando): cima/baixo como sempre, esquerda/
                    // direita movem o cursor do texto.
                    Keys.onDownPressed: root.selected = Math.min(
                        root.selected + (root.gridMode ? 5 : 1), root.results.length - 1)
                    Keys.onUpPressed: root.selected = Math.max(
                        root.selected - (root.gridMode ? 5 : 1), 0)
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_PageDown) {
                            root.selected = Math.min(root.selected + (root.gridMode ? 20 : 8), root.results.length - 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_PageUp) {
                            root.selected = Math.max(root.selected - (root.gridMode ? 20 : 8), 0)
                            event.accepted = true
                        } else if (root.gridMode && event.key === Qt.Key_Right) {
                            root.selected = Math.min(root.selected + 1, root.results.length - 1)
                            event.accepted = true
                        } else if (root.gridMode && event.key === Qt.Key_Left) {
                            root.selected = Math.max(root.selected - 1, 0)
                            event.accepted = true
                        }
                    }
                    onTextChanged: { root.selected = 0; list.contentY = 0; grid.contentY = 0 }
                }
                Text { anchors.left: parent.left; anchors.leftMargin: 46; anchors.verticalCenter: parent.verticalCenter
                    visible: opacity > 0.01; opacity: query.text === "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                    text: I18n.tr("Buscar app, calcular ou > comando")
                    color: Design.muted; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: Design.textTitle }
            }
            Text {
                visible: opacity > 0.01
                opacity: root.calcResult !== "" ? 1 : 0
                scale: root.calcResult !== "" ? 1 : Motion.exitScale
                transformOrigin: Item.Left
                Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                Behavior on scale { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
                Layout.leftMargin: Design.space4; Layout.preferredHeight: root.calcResult !== "" ? 40 : 0
                verticalAlignment: Text.AlignVCenter
                text: root.calcResult; color: Theme.primary
                font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: Design.textDisplay; font.weight: Design.weightStrong
            }
            RowLayout {
                Layout.fillWidth: true; visible: root.gridMode
                Layout.leftMargin: Design.space4; Layout.rightMargin: Design.space4
                Label { text: I18n.tr("Aplicativos").toUpperCase()
                    font.pixelSize: Design.textMicro; font.weight: Design.weightStrong
                    color: Design.faint; font.letterSpacing: Design.letterSpacingEyebrow }
                Item { Layout.fillWidth: true }
                Label { text: root.results.length + ""
                    font.pixelSize: Design.textCaption; color: Design.faint; tabular: true }
            }
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                visible: root.gridMode
                GridView {
                    id: grid
                    anchors.fill: parent
                    anchors.rightMargin: grid.contentHeight > grid.height ? 10 : 0
                    model: root.results
                    clip: true
                    cellWidth: Math.floor(width / 5)
                    cellHeight: 104
                    boundsBehavior: Flickable.StopAtBounds
                    flickDeceleration: 2500
                    maximumFlickVelocity: 4000
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: grid.cellWidth - 8; height: 96
                        radius: Design.radiusLg
                        color: index === root.selected ? Design.activeBg
                            : cellMa.containsMouse ? Design.surface2 : "transparent"
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: cellMa.pressed ? Motion.cardPressScale : 1
                        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: Design.space8
                            spacing: Design.space6
                            Item { Layout.alignment: Qt.AlignHCenter
                                width: 44; height: 44
                                Rectangle { anchors.fill: parent; radius: Design.radiusMd
                                    color: Design.surface2
                                    visible: appIcon.status !== Image.Ready
                                    Icon { anchors.centerIn: parent; glyph: "\uf00a"
                                        font.pixelSize: Design.textTitle; color: Design.muted } }
                                Image { id: appIcon; anchors.fill: parent
                                    source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                                    sourceSize.width: 88; sourceSize.height: 88
                                    fillMode: Image.PreserveAspectFit; asynchronous: true } }
                            Label { Layout.fillWidth: true
                                text: modelData.name; color: Design.ink
                                font.pixelSize: Design.textSmall; font.weight: Design.weightLabel
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap; maximumLineCount: 2
                                elide: Text.ElideRight }
                            Item { Layout.fillHeight: true }
                        }
                        MouseArea { id: cellMa; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selected = index
                            onClicked: { Config.launchApp(modelData); root.open = false } }
                    }
                }
                SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
                    anchors.bottom: parent.bottom; target: grid }
            }
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                visible: !root.gridMode
                ListView {
                    id: list
                    anchors.fill: parent
                    anchors.rightMargin: list.contentHeight > list.height ? 10 : 0
                    model: root.results
                    clip: true
                    spacing: Design.space4
                    boundsBehavior: Flickable.StopAtBounds
                    flickDeceleration: 2500
                    maximumFlickVelocity: 4000
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            const step = event.angleDelta.y / 120 * 168
                            list.contentY = Math.max(0, Math.min(
                                list.contentHeight - list.height, list.contentY - step))
                            event.accepted = true
                        }
                    }
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: list.width; height: 52; radius: Design.radiusMd
                        color: index === root.selected ? Design.activeBg : "transparent"
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        // Stagger so na abertura: filtrar cria delegates ja
                        // abertos (opacity inicial 1), sem reanimar a cada tecla.
                        opacity: root.open ? 1 : 0
                        scale: rowMa.pressed ? Motion.rowPressScale : 1
                        transform: Translate { y: root.open ? 0 : Motion.itemShift
                            Behavior on y { SequentialAnimation {
                                PauseAnimation { duration: root.open ? Math.min(index, 7) * Motion.stagger : 0 }
                                NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                    easing.type: root.open ? Motion.easeSettle : Motion.easeExit } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: root.open ? Math.min(index, 7) * Motion.stagger : 0 }
                            NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                easing.type: root.open ? Motion.easeOut : Motion.easeExit } } }
                        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Design.space10; anchors.rightMargin: Design.space14
                            spacing: Design.space12
                            Rectangle {
                                width: 36; height: 36; radius: Design.radiusSm; color: Design.surface2
                                Layout.alignment: Qt.AlignVCenter
                                Image {
                                    anchors.centerIn: parent; width: 24; height: 24
                                    source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: Design.space1
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name; color: Design.ink
                                    font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: Design.textTitle
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: modelData.genericName || modelData.comment || ""
                                    color: Design.muted
                                    font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: Design.textSmall
                                    elide: Text.ElideRight
                                }
                            }
                            Icon {
                                glyph: "\uf054"; font.pixelSize: Design.textCaption
                                color: Theme.primary
                                opacity: index === root.selected ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                        MouseArea { id: rowMa; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selected = index
                            onClicked: { Config.launchApp(modelData); root.open = false } }
                    }
                }
                SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
                    anchors.bottom: parent.bottom; target: list }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: opacity > 0.01
                opacity: root.results.length > 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                Layout.leftMargin: Design.space4; Layout.rightMargin: Design.space4
                Text {
                    text: root.results.length + " " + I18n.tr("Apps")
                    color: Design.muted; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: Design.textCaption
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.gridMode ? "←↑↓→ · Enter · Esc" : "↑↓ · PgUp/PgDn · Enter · Esc"
                    color: Design.muted; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: Design.textCaption
                }
            }
        }
    }
}
