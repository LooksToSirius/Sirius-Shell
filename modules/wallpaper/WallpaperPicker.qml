import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../theme"
import "../../config"
import "../../components"
import "../../services"

// Seletor de wallpaper em carrossel de tiras: selecionada larga
// no centro, vizinhas comprimidas nas bordas, fundo desfocado
// do wallpaper atual. Setas/h/l e roda navegam, Enter aplica
// pelo caminho existente (Wallpaper.set -> wallpaper.sh ->
// matugen/borda/browser/Spicetify), Esc fecha sem aplicar.
// Sem pre-visualizacao ao vivo: aplicar e explicito, o fundo
// so muda no Enter — navegar nao dispara matugen a cada tecla.
PanelWindow {
    id: root
    property bool open: false
    property var items: []
    property int selected: 0
    property bool loading: false
    property string error: ""
    readonly property int radius: 9
    readonly property var currentItem:
        items.length > 0 && selected >= 0 && selected < items.length
            ? items[selected] : null

    function toggle() { open = !open }
    function move(delta) {
        if (items.length === 0) return
        selected = Math.max(0, Math.min(items.length - 1, selected + delta))
    }
    function applySelected() {
        if (!currentItem) return
        Config.set("wallpaper", currentItem.path)
        Wallpaper.set(currentItem.path)
        open = false
    }
    function reload() {
        loading = true
        listProc.command = ["python3",
            Quickshell.shellDir + "/scripts/wallpapers.py",
            "list", Config.wallpaperDir]
        listProc.running = true
    }
    function prepareThumbs() {
        if (items.length === 0 || prepareProc.running) return
        prepareProc.command = ["python3",
            Quickshell.shellDir + "/scripts/wallpapers.py",
            "prepare", Config.wallpaperDir,
            String(selected), String(radius)]
        prepareProc.running = true
    }
    onOpenChanged: if (open) { reload(); keys.forceActiveFocus() }
    onSelectedChanged: prepareTimer.restart()
    Timer { id: prepareTimer; interval: 350; onTriggered: root.prepareThumbs() }

    Process { id: listProc
        stdout: StdioCollector { onStreamFinished: {
            root.loading = false
            try {
                const d = JSON.parse(text)
                root.items = d.items || []
                root.error = d.error || ""
            } catch (e) {
                root.items = []
                root.error = "parse"
            }
            // Abre no wallpaper em uso, se ele estiver na pasta.
            const cur = Wallpaper.current || Config.wallpaper
            const idx = root.items.findIndex(it => it.path === cur)
            root.selected = idx >= 0 ? idx : 0
            root.prepareThumbs()
        } } }
    Process { id: prepareProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const d = JSON.parse(text)
                if (d.items && d.items.length === root.items.length)
                    root.items = d.items
            } catch (e) {}
        } } }

    visible: open || bg.opacity > 0.01
    anchors.top: true; anchors.left: true
    anchors.right: true; anchors.bottom: true
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur
        ? "sirius:wallpaper" : "siriusnoblur:wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        id: keys
        anchors.fill: parent
        focus: root.open
        Keys.onPressed: event => {
            if (!root.open) return
            switch (event.key) {
            case Qt.Key_Escape: root.open = false; break
            case Qt.Key_Left: case Qt.Key_H: root.move(-1); break
            case Qt.Key_Right: case Qt.Key_L: root.move(1); break
            case Qt.Key_Home: root.selected = 0; break
            case Qt.Key_End:
                root.selected = Math.max(0, root.items.length - 1); break
            case Qt.Key_Return: case Qt.Key_Enter:
                root.applySelected(); break
            default: return
            }
            event.accepted = true
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Theme.scrim
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation {
            duration: root.open ? Motion.slow : Motion.exit
            easing.type: root.open ? Motion.easeOut : Motion.easeExit } }

        // Fundo: wallpaper atual desfocado, decode pequeno.
        Image {
            id: bgImg
            anchors.fill: parent
            source: (Wallpaper.current || Config.wallpaper)
                ? "file://" + encodeURI(Wallpaper.current || Config.wallpaper)
                : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            sourceSize.width: 320
            sourceSize.height: 180
            opacity: status === Image.Ready ? 0.55 : 0
            layer.enabled: true
            layer.effect: MultiEffect {
                blurEnabled: true; blur: 0.9; blurMax: 64
            }
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, Theme.light ? 0.18 : 0.32)
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.open = false
            onWheel: wheel => {
                if (wheel.angleDelta.y < 0 || wheel.angleDelta.x < 0)
                    root.move(1)
                else if (wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0)
                    root.move(-1)
                wheel.accepted = true
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Design.space48
            spacing: Design.space18
            opacity: root.open ? 1 : 0
            scale: root.open ? 1 : Motion.exitScale
            Behavior on opacity { NumberAnimation {
                duration: root.open ? Motion.slow : Motion.exit
                easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
            Behavior on scale { NumberAnimation {
                duration: root.open ? Motion.slow : Motion.exit
                easing.type: Motion.easeReveal
                easing.overshoot: root.open ? Motion.overshoot : 0 } }

            RowLayout {
                Layout.fillWidth: true
                spacing: Design.space12
                Label {
                    text: I18n.tr("Wallpaper")
                    font.pixelSize: Design.textHeading
                    font.weight: Design.weightStrong
                    color: Design.ink
                }
                Label {
                    visible: root.items.length > 0
                    text: (root.selected + 1) + " / " + root.items.length
                    font.pixelSize: Design.textBody
                    color: Design.muted
                    tabular: true
                }
                Item { Layout.fillWidth: true }
                Label {
                    text: I18n.tr("Enter aplica · Esc fecha")
                    font.pixelSize: Design.textCaption
                    color: Design.faint
                }
            }

            // Carrossel: tiras posicionadas por distancia da selecao.
            Item {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real selW:
                    Math.min(width * 0.40, height * 1.55)
                readonly property real selH: Math.min(height * 0.86, selW / 1.55)
                function stripW(dist) {
                    if (dist === 0) return selW
                    return Math.max(30, selW * 0.115 - (dist - 1) * 5)
                }
                function stripH(dist) {
                    if (dist === 0) return selH
                    return selH * Math.max(0.72, 0.94 - dist * 0.035)
                }
                function stripX(index) {
                    const gap = Design.space8
                    let x = (width - selW) / 2
                    if (index === root.selected) return x
                    if (index > root.selected) {
                        x += selW + gap
                        for (let i = root.selected + 1; i < index; i++)
                            x += stripW(i - root.selected) + gap
                        return x
                    }
                    for (let i = index; i < root.selected; i++)
                        x -= stripW(root.selected - i) + gap
                    return x
                }
                Repeater {
                    model: root.items
                    SiriusWallpaperStrip {
                        required property var modelData
                        required property int index
                        readonly property int dist:
                            Math.abs(index - root.selected)
                        path: modelData.path
                        thumb: modelData.thumb
                        thumbReady: !!modelData.thumbReady
                        selected: index === root.selected
                        current: modelData.path
                            === (Wallpaper.current || Config.wallpaper)
                        near: dist <= root.radius
                        distance: dist
                        visible: dist <= root.radius
                        width: stage.stripW(dist)
                        height: stage.stripH(dist)
                        x: stage.stripX(index)
                        y: (stage.height - height) / 2
                        z: root.radius - dist
                        onTapped: {
                            if (index === root.selected)
                                root.applySelected()
                            else
                                root.selected = index
                        }
                    }
                }
                SiriusEmptyState {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, 520)
                    visible: !root.loading && root.items.length === 0
                    glyph: "\uf03e"
                    text: I18n.tr("Nenhum wallpaper nesta pasta")
                    subtitle: Config.wallpaperDir
                }
                Label {
                    anchors.centerIn: parent
                    visible: root.loading && root.items.length === 0
                    text: I18n.tr("Carregando…")
                    font.pixelSize: Design.textBody
                    color: Design.muted
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Design.space2
                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.currentItem ? root.currentItem.name : ""
                    font.pixelSize: Design.textBodyLg
                    font.weight: Design.weightStrong
                    color: Design.ink
                    elide: Text.ElideMiddle
                }
                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    visible: text !== ""
                    text: root.currentItem && root.currentItem.folder
                        ? root.currentItem.folder : ""
                    font.pixelSize: Design.textCaption
                    color: Design.muted
                }
            }
        }
    }
}
