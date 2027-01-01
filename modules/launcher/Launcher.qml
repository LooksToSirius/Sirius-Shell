import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
// Busca federada: apps, arquivos, web, configuracoes e atalhos,
// cada resultado rotulado pela fonte. Calculadora e > comando seguem.
PanelWindow {
    id: root
    property bool open: false
    // Multi-monitor: abre na tela ativa registrada em Screens.
    property var screenOverride: null
    screen: screenOverride
    signal openSection(string section)
    signal openBinds()
    property bool enteredOnce: false
    onOpenChanged: if (open) enteredOnce = true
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
    readonly property real menuW: Math.min(Design.widthLauncher,
        (root.screen ? root.screen.width : 1920) - Design.space24)
    // Altura fixa 680x580 (L4): grade e lista ocupam a mesma janela,
    // filtrar nao faz a altura pular; conteudo rola dentro.
    readonly property real menuH: Math.min(580,
        (root.screen ? root.screen.height : 1080) - Design.surfaceTop - Design.space24)
    implicitWidth: mover.dragging
        ? (root.screen ? root.screen.width : 1920) : menuW
    implicitHeight: mover.dragging
        ? (root.screen ? root.screen.height : 1080) : menuH
    readonly property bool gridMode: query.text.trim() === ""
    readonly property int navCount: gridMode ? results.length : fedResults.length
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property int selected: 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive ? "sirius:launcher" : "siriusnoblur:" + "sirius:launcher".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    KeyboardScope { id: keyboardScope; active: root.open
        targetItem: panel }
    Shortcut { sequence: "Tab"; enabled: root.open
        onActivated: keyboardScope.move(1) }
    Shortcut { sequence: "Shift+Tab"; enabled: root.open
        onActivated: keyboardScope.move(-1) }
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
    // --- Busca federada (query nao vazia) ---
    property var fileHits: []
    property string fileQuery: ""
    Timer { id: fileDebounce; interval: 220; onTriggered: {
        if (!Config.searchFilesEnabled || root.q.length < 2) { root.fileHits = []; return }
        root.fileQuery = root.q
        fileProc.command = ["python3", Quickshell.shellDir + "/scripts/search.py", "files", query.text.trim()]
        fileProc.running = true } }
    Process { id: fileProc
        stdout: StdioCollector { onStreamFinished: {
            if (root.fileQuery !== root.q) return
            try { root.fileHits = JSON.parse(text) } catch (e) { root.fileHits = [] } } } }
    function norm(x) { return (x || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    readonly property var settingSections: [
        ["tema","Tema","wallpaper cores tema"],["barra","Barra","barra relogio"],
        ["desktop","Desktop","widgets dashboard"],["paineis","Painéis","painel blur"],["fonte","Fonte","fonte tipografia"],
        ["paineis","Animações","animacao movimento"],["paineis","Transparência","blur opacidade"],
        ["analisador","Analisador","espectro lufs"],["musica","Produção Musical","daw audio"],
        ["aplicativos","Aplicativos","gtk icones navegador"],["terminal","Terminal","kitty shell"],
        ["terminal","Programação","editor git neovim"],["jogos","Jogos","steam mangohud fps"],
        ["tela","Tela","monitor resolucao"],["teclado","Teclado","layout ime"],["sistema","Idioma","linguagem language"],
        ["captura","Captura","screenshot print gravar"],["atalhos","Atalhos","keybinds binds"],
        ["otimizacoes","Otimizações","performance energia"],["sistema","Sistema","notificacoes backup"]]
    readonly property var fedResults: {
        if (q === "" || q.startsWith(">") || isCalc) return []
        const out = []
        for (const a of root.results.slice(0, 6))
            out.push({ kind: "app", title: a.name, sub: a.genericName || a.comment || "", app: a })
        const nq = norm(q)
        for (const sec of settingSections)
            if (norm(I18n.tr(sec[1]) + " " + sec[2]).includes(nq))
                out.push({ kind: "settings", title: I18n.tr(sec[1]), sub: I18n.tr("Configurações"), section: sec[0], glyph: "\uf013" })
        for (const id in Config.keybinds) {
            const combo = Config.keybinds[id] || ""
            if (combo && norm(id + " " + combo).includes(nq))
                out.push({ kind: "bind", title: id, sub: combo, glyph: "\uf11c" })
        }
        for (const f of fileHits)
            out.push({ kind: "file", title: f.name, sub: f.dir, path: f.path, glyph: f.isDir ? "\uf07b" : "\uf15b" })
        if (Config.searchWebEnabled)
            out.push({ kind: "web", title: I18n.tr("Buscar na web") + ": " + query.text.trim(),
                       sub: "DuckDuckGo", glyph: "\uf0ac" })
        return out.slice(0, 24)
    }
    function activate(r) {
        if (!r) return
        root.open = false
        if (r.kind === "app") Config.launchApp(r.app)
        else if (r.kind === "settings") root.openSection(r.section)
        else if (r.kind === "bind") root.openBinds()
        else if (r.kind === "file") Quickshell.execDetached(["xdg-open", r.path])
        else if (r.kind === "web") Quickshell.execDetached(["xdg-open",
            "https://duckduckgo.com/?q=" + encodeURIComponent(query.text.trim())])
    }
    onSelectedChanged: {
        if (gridMode && grid.count > 0)
            grid.positionViewAtIndex(Math.min(selected, grid.count - 1), GridView.Contain)
        else if (list.count > 0)
            list.positionViewAtIndex(Math.min(selected, list.count - 1), ListView.Contain)
    }
    MorphSurface {
        id: panel
        surfaceName: "launcher"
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
            menuKey: "launcher"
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
            anchors.fill: parent; anchors.margins: Design.panelPad; spacing: Design.space12
            opacity: panel.reveal
            transform: Translate { y: (1 - panel.reveal) * Motion.itemShift }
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
                    font.pixelSize: Design.textTitleLg
                    onAccepted: {
                        if (root.calcResult !== "") { Quickshell.execDetached(["wl-copy", root.calcResult.slice(2)]); root.open = false; return }
                        if (text.trim().startsWith(">")) {
                            Quickshell.execDetached(["sh", "-c", text.trim().slice(1).trim()])
                            root.open = false; return
                        }
                        root.activate(root.fedResults[Math.min(root.selected, root.fedResults.length - 1)])
                    }
                    Keys.onEscapePressed: root.open = false
                    // Grade: setas +-1/+-5, PgUp/PgDn +-20. Lista
                    // (digitando): cima/baixo como sempre, esquerda/
                    // direita movem o cursor do texto.
                    Keys.onDownPressed: root.selected = Math.min(
                        root.selected + (root.gridMode ? 5 : 1), root.navCount - 1)
                    Keys.onUpPressed: root.selected = Math.max(
                        root.selected - (root.gridMode ? 5 : 1), 0)
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_PageDown) {
                            root.selected = Math.min(root.selected + (root.gridMode ? 20 : 8), root.navCount - 1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_PageUp) {
                            root.selected = Math.max(root.selected - (root.gridMode ? 20 : 8), 0)
                            event.accepted = true
                        } else if (root.gridMode && event.key === Qt.Key_Right) {
                            root.selected = Math.min(root.selected + 1, root.navCount - 1)
                            event.accepted = true
                        } else if (root.gridMode && event.key === Qt.Key_Left) {
                            root.selected = Math.max(root.selected - 1, 0)
                            event.accepted = true
                        }
                    }
                    onTextChanged: { root.selected = 0; list.contentY = 0; grid.contentY = 0; fileDebounce.restart() }
                }
                Text { anchors.left: parent.left; anchors.leftMargin: 46; anchors.verticalCenter: parent.verticalCenter
                    visible: opacity > 0.01; opacity: query.text === "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                    text: I18n.tr("Buscar apps, arquivos, web, configurações…")
                    color: Design.muted; font.family: Config.fontFamily
                    font.pixelSize: Design.textTitle }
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
                    font.pixelSize: Design.textDisplay; font.weight: Design.weightStrong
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
                                // Grade: modelData e DesktopEntry (name/icon),
                                // nao o objeto federado (title). title aqui
                                // era undefined: warning QString + nome vazio.
                                text: modelData.name || ""; color: Design.ink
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
                    model: root.fedResults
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
                                    visible: modelData.kind === "app"
                                    source: modelData.app ? Quickshell.iconPath(modelData.app.icon, "application-x-executable") : ""
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }
                                Icon { anchors.centerIn: parent
                                    visible: modelData.kind !== "app"
                                    glyph: modelData.glyph || "\uf002"
                                    font.pixelSize: Design.textTitle; color: Design.muted }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: Design.space1
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title; color: Design.ink
                                    font.family: Config.fontFamily
                    font.pixelSize: Design.textTitle
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: modelData.sub || ""
                                    color: Design.muted
                                    font.family: Config.fontFamily
                    font.pixelSize: Design.textSmall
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
                            onClicked: root.activate(modelData) }
                    }
                }
                SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
                    anchors.bottom: parent.bottom; target: list }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: opacity > 0.01
                opacity: (root.gridMode ? root.results.length : root.fedResults.length) > 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                Layout.leftMargin: Design.space4; Layout.rightMargin: Design.space4
                Text {
                    text: root.gridMode ? root.results.length + " " + I18n.tr("Apps") : root.fedResults.length + " " + I18n.tr("resultados")
                    color: Design.muted; font.family: Config.fontFamily
                    font.pixelSize: Design.textCaption
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.gridMode ? "←↑↓→ · Enter · Esc" : "↑↓ · PgUp/PgDn · Enter · Esc"
                    color: Design.muted; font.family: Config.fontFamily
                    font.pixelSize: Design.textCaption
                }
            }
        }
    }
}
