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
    // Posicao continua da selecao: uma unica animacao dirige
    // largura/altura/x/veu de todas as tiras (distancia fracionaria).
    // Interromper no meio redireciona do valor atual, nunca reinicia.
    property real pos: 0
    property bool posReady: false
    Behavior on pos { enabled: root.posReady
        NumberAnimation { duration: Motion.content
            easing.type: Motion.easeSettle
            easing.overshoot: Motion.overshoot * 0.4 } }
    // Revelacao de abertura/fechamento: 0..1, tiras entram com
    // stagger a partir do centro e saem na ordem inversa.
    property real reveal: (open && items.length > 0) ? 1 : 0
    Behavior on reveal { NumberAnimation {
        duration: root.open ? Motion.slow + Motion.stagger * 6
                            : Motion.exit + Motion.stagger * 3
        easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
    property bool applying: false
    property bool online: false
    property string onlineQuery: "landscape"
    property real wheelAcc: 0
    readonly property int radius: 9
    readonly property var currentItem:
        items.length > 0 && selected >= 0 && selected < items.length
            ? items[selected] : null

    function toggle() { open = !open }
    function move(delta) {
        if (items.length === 0 || applying) return
        selected = Math.max(0, Math.min(items.length - 1, selected + delta))
        pos = selected
    }
    function jump(index) {
        if (applying) return
        selected = Math.max(0, Math.min(items.length - 1, index))
        pos = selected
    }
    function applySelected() {
        if (!currentItem || applying) return
        if (currentItem.online) {
            applying = true
            downloadProc.command = ["python3",
                Quickshell.shellDir + "/scripts/wallpapers.py",
                "download", currentItem.url, Config.wallpaperDir,
                currentItem.name]
            downloadProc.running = true
            return
        }
        Config.set("wallpaper", currentItem.path)
        // Animado por shader liga a camada; comum desliga.
        Config.set("wallpaperShader", currentItem.shader || "")
        Wallpaper.set(currentItem.path)
        // Confirmacao visual breve na tira antes de fechar;
        // desligada fecha na hora (duracao 0).
        applying = true
        applyTimer.interval = Motion.style === "desligada" ? 1
            : Math.max(120, Motion.fast + 60)
        applyTimer.restart()
    }
    Timer { id: applyTimer; onTriggered: {
        root.open = false; root.applying = false } }
    function reload() {
        loading = true
        listProc.command = online
            ? ["python3", Quickshell.shellDir + "/scripts/wallpapers.py",
               "online", onlineQuery]
            : ["python3", Quickshell.shellDir + "/scripts/wallpapers.py",
               "list", Config.wallpaperDir]
        listProc.running = true
    }
    function toggleOnline() {
        online = !online
        items = []
        reload()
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
            root.posReady = false
            root.pos = root.selected
            root.posReady = true
            root.prepareThumbs()
        } } }
    Process { id: downloadProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const d = JSON.parse(text)
                if (d.path) {
                    Config.set("wallpaper", d.path)
                    Config.set("wallpaperShader", "")
                    Wallpaper.set(d.path)
                    root.error = ""
                } else root.error = d.error || "download"
            } catch (e) { root.error = "download" }
            root.applying = false
            if (!root.error) root.open = false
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
    WlrLayershell.namespace: Config.panelBlurActive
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
            case Qt.Key_Tab: root.toggleOnline(); break
            case Qt.Key_Left: case Qt.Key_H: root.move(-1); break
            case Qt.Key_Right: case Qt.Key_L: root.move(1); break
            case Qt.Key_Home: root.jump(0); break
            case Qt.Key_End: root.jump(root.items.length - 1); break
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
                // Acumula delta: roda rapida nao pula tiras nem
                // reinicia a animacao a cada evento.
                root.wheelAcc += wheel.angleDelta.y !== 0
                    ? wheel.angleDelta.y : wheel.angleDelta.x
                while (root.wheelAcc <= -60) {
                    root.move(1); root.wheelAcc += 60 }
                while (root.wheelAcc >= 60) {
                    root.move(-1); root.wheelAcc -= 60 }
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
                    text: root.online
                        ? I18n.tr("Online · CC0 e domínio público · Tab volta")
                        : I18n.tr("Disco · Tab busca online")
                    font.pixelSize: Design.textCaption
                    color: Design.muted
                    MouseArea { anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleOnline() }
                }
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
                // Geometria continua: largura/altura interpolam entre
                // distancias inteiras; x integra largura+gap ao longo
                // do deslocamento fracionario — vizinhas empurram
                // com inercia, sem salto ao segurar a seta.
                function widthInt(d) {
                    if (d === 0) return selW
                    return Math.max(30, selW * 0.115 - (d - 1) * 5)
                }
                function heightInt(d) {
                    if (d === 0) return selH
                    return selH * Math.max(0.72, 0.94 - d * 0.035)
                }
                function lerpInt(fn, d) {
                    const lo = Math.floor(d), f = d - lo
                    return fn(lo) + (fn(lo + 1) - fn(lo)) * f
                }
                function stripW(d) { return lerpInt(widthInt, d) }
                function stripH(d) { return lerpInt(heightInt, d) }
                function stripX(index) {
                    const o = index - root.pos
                    if (Math.abs(o) > root.radius + 1)
                        return o < 0 ? -width : width * 2
                    const gap = Design.space8
                    const steps = 16
                    let integral = 0
                    for (let i = 0; i < steps; i++) {
                        const t = Math.abs(o) * (i + 0.5) / steps
                        integral += (stripW(t) + gap) * Math.abs(o) / steps
                    }
                    const center = width / 2
                        + (o < 0 ? -integral : integral)
                    return center - stripW(Math.abs(o)) / 2
                }
                Repeater {
                    model: root.items
                    SiriusWallpaperStrip {
                        required property var modelData
                        required property int index
                        readonly property real dist:
                            Math.abs(index - root.pos)
                        path: modelData.path
                        thumb: modelData.thumb
                        thumbReady: !!modelData.thumbReady
                        selected: index === root.selected
                        applying: root.applying
                            && index === root.selected
                        reveal: root.reveal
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
                                root.jump(index)
                        }
                    }
                }
                SiriusEmptyState {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, 520)
                    visible: !root.loading && root.items.length === 0
                    glyph: "\uf03e"
                    text: root.online ? I18n.tr("Nada online agora, confira a rede") : I18n.tr("Nenhum wallpaper nesta pasta")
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
                    text: root.currentItem && root.currentItem.online
                        ? (root.currentItem.license
                           + (root.currentItem.creator
                              ? " · " + root.currentItem.creator : ""))
                        : root.currentItem && root.currentItem.shader
                        ? I18n.tr("Sirius animado · reage à música")
                        : root.currentItem && root.currentItem.folder
                        ? root.currentItem.folder : ""
                    font.pixelSize: Design.textCaption
                    color: Design.muted
                }
            }
        }
    }
}
