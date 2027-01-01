import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../theme"
import "../config"
import "../services"

// Previa fiel das escolhas de tema, dentro das configuracoes.
// Um componente, um modo por secao: a miniatura usa a paleta, o
// material, a barra e o wallpaper reais, e acompanha os ajustes
// ao vivo. Passar o mouse numa opcao mostra a previa dela antes
// de aplicar (overrides); clicar aplica de verdade na shell.
// Nada aqui grava configuracao: e so desenho.
Item {
    id: root
    property string mode: "shell" // shell|bar|panel|desktop|analyzer|apps|spotify
    property var paletteOverride: null // preset sob o mouse (objeto da paleta)
    property string barStyleOverride: ""
    property string materialOverride: ""
    property string desktopStyleOverride: ""
    property string gtkName: Config.sysGtkTheme
    property string iconName: Config.sysIconTheme
    property string cursorName: Config.sysCursorTheme
    property string analyzerStyleOverride: ""
    property string analyzerColorOverride: ""
    property string analyzerBgOverride: ""
    property string spotifyStyleOverride: ""
    property string spotifyCornersOverride: ""
    property string spotifyFontOverride: ""
    readonly property string aStyle: analyzerStyleOverride !== ""
        ? analyzerStyleOverride : Config.analyzerStyle
    readonly property string aColorMode: analyzerColorOverride !== ""
        ? analyzerColorOverride : Config.analyzerColorMode
    property string caption: ""

    Layout.fillWidth: true
    implicitHeight: mode === "analyzer" ? 96
        : mode === "bar" ? 118
        : mode === "spotify" ? 176
        : 158
    clip: true

    // ---------- paleta efetiva (real ou sob o mouse) ----------
    readonly property var pal: paletteOverride || Theme.palette
    function col(v, fb) { return v ? Qt.color(v) : Qt.color(fb) }
    readonly property color pBg: col(pal.background, "#141218")
    readonly property color pSurface: col(pal.surface, "#211f26")
    readonly property color pPrimary: col(pal.primary, "#d0bcff")
    readonly property color pSecondary: col(pal.secondary, "#ccc2dc")
    readonly property color pTertiary: col(pal.tertiary, "#efb8c8")
    readonly property color pText: col(pal.text, "#e6e0e9")
    readonly property color pTextVar: col(pal.textVariant, "#cac4d0")
    readonly property bool pLight: Theme.lum(String(pal.background || "#141218")) > 0.55
    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t,
                       a.b + (b.b - a.b) * t, 1)
    }
    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function elevate(c, amt, a) {
        return Qt.rgba(c.r + (1 - c.r) * amt, c.g + (1 - c.g) * amt,
                       c.b + (1 - c.b) * amt, a)
    }

    // ---------- material dos menus (real ou sob o mouse) ----------
    readonly property string material: materialOverride !== ""
        ? materialOverride : Config.panelMaterialEffective
    readonly property bool matGlass: ["vidro", "acrilico", "tingido",
        "aurora", "gotas", "fluido", "geada", "nevoa", "miragem",
        "prisma", "ondulacao", "agua"].indexOf(material) >= 0
    readonly property real matAlpha: material === "opaco" ? 1
        : material === "mica" ? Math.max(Config.panelOpacity, 0.94)
        : matGlass ? Math.min(Config.panelOpacity, 0.72)
        : Config.panelOpacity
    readonly property real matTint: material === "tingido" ? 0.16
        : material === "mica" ? 0.10
        : material === "acrilico" ? 0.08 : 0
    readonly property color panelCol: {
        if (!paletteOverride && materialOverride === "")
            return Theme.panelColor
        let base = pLight ? alpha(pBg, matAlpha)
            : Theme.deepBlack ? Qt.rgba(3/255, 3/255, 8/255, matAlpha)
            : elevate(pBg, 0.045, matAlpha)
        if (matTint > 0)
            base = Qt.rgba(base.r + (pPrimary.r - base.r) * matTint,
                           base.g + (pPrimary.g - base.g) * matTint,
                           base.b + (pPrimary.b - base.b) * matTint, matAlpha)
        return base
    }
    readonly property color capsuleCol: !paletteOverride
        ? Theme.capsuleColor
        : pLight ? alpha(pBg, Config.capsuleOpacity)
        : Theme.deepBlack ? Qt.rgba(3/255, 3/255, 8/255, Config.capsuleOpacity)
        : elevate(pBg, 0.018, Config.capsuleOpacity)

    // ---------- barra (estilo real ou sob o mouse) ----------
    readonly property string barStyle: barStyleOverride !== ""
        ? barStyleOverride : Config.barStyle
    function barOptFor(key) {
        if (barStyle === Config.barStyle) return Config.barOpt(key)
        const stored = (Config.barStyleSettings || {})[barStyle] || {}
        if (stored[key] !== undefined) return stored[key]
        const d = Config.barStyleDefaults[barStyle]
            || Config.barStyleDefaults["capsulas"]
        return d[key]
    }
    readonly property string desktopStyle: desktopStyleOverride !== ""
        ? desktopStyleOverride : Config.desktopStyle

    // ---------- fundo: wallpaper real ----------
    Rectangle {
        anchors.fill: parent
        radius: Design.radiusMd
        color: root.pBg
        Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    }
    Image {
        id: wpImg
        anchors.fill: parent
        visible: root.mode !== "apps" && root.mode !== "spotify"
            && root.mode !== "analyzer" && source !== ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 720
        source: visible && Wallpaper.current
            ? "file://" + Wallpaper.current : ""
    }
    Rectangle { // veu leve pra miniatura ler sobre qualquer wallpaper
        anchors.fill: parent
        visible: wpImg.visible
        color: root.pLight ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.18)
    }
    Rectangle {
        anchors.fill: parent
        radius: Design.radiusMd
        color: "transparent"
        border.width: 1
        border.color: Design.hairline
        z: 50
    }
    Label {
        visible: root.caption !== ""
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Design.space8
        z: 51
        text: root.caption
        font.pixelSize: Design.textCaption
        color: root.pText
        Rectangle {
            anchors.fill: parent
            anchors.margins: -5
            z: -1
            radius: 6
            color: Qt.rgba(0, 0, 0, 0.45)
        }
    }

    // ---------- pecas ----------
    component SkeletonLine: Rectangle {
        property real frac: 0.6
        property color tint: root.pTextVar
        height: 5
        radius: 3
        color: root.alpha(tint, 0.45)
    }

    component MiniBar: Item {
        id: bar
        readonly property real thick: Math.max(24,
            Math.min(52, root.barOptFor("thickness") * 0.82))
        readonly property real rad: Math.min(root.barOptFor("radius"),
            thick / 2)
        readonly property color bgCol: root.alpha(root.capsuleCol,
            root.barOptFor("opacity"))
        readonly property bool band: ["solida", "macos", "gnome",
            "flutuante"].indexOf(root.barStyle) >= 0
        readonly property bool islands: root.barStyle === "ilhas"
        readonly property bool flat: root.barStyle !== "capsulas"
        height: thick
        width: parent.width * Math.max(40,
            Math.min(100, Config.barWidthPercent)) / 100
        x: Config.barAlign === "left" ? 0
            : Config.barAlign === "right" ? parent.width - width
            : (parent.width - width) / 2
        y: Config.barPosition === "bottom"
            ? parent.height - height - root.barOptFor("margin") * 0.6
            : root.barOptFor("margin") * 0.6

        Rectangle { // faixa continua / pilula flutuante
            anchors.fill: parent
            visible: bar.band
            radius: root.barStyle === "flutuante" ? bar.rad : 0
            color: bar.bgCol
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
        }
        // grupo esquerdo
        Rectangle {
            id: leftGroup
            anchors.left: parent.left
            anchors.leftMargin: root.barOptFor("sideMargin") * parent.width / 1600
            anchors.verticalCenter: parent.verticalCenter
            height: bar.flat && !bar.islands ? parent.height : bar.thick - 10
            width: leftRow.implicitWidth + 20
            radius: bar.rad
            color: bar.flat && !bar.islands ? "transparent" : bar.bgCol
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            Row {
                id: leftRow
                anchors.centerIn: parent
                spacing: Math.max(4, root.barOptFor("spacing"))
                Item {
                    width: 16; height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool tinted: Config.logoColorMode !== "original"
                    readonly property color tint: Config.logoColorMode === "tema"
                        ? root.pPrimary
                        : Config.logoColorMode === "aleatoria"
                        ? Config.logoRandomColor : Config.logoColor
                    Image {
                        id: miniLogo
                        anchors.fill: parent
                        source: Config.logoSource(Profile.effectiveLogo)
                        sourceSize.width: 32; sourceSize.height: 32
                        fillMode: Image.PreserveAspectFit
                        visible: opacity > 0.01
                        opacity: parent.tinted ? 0 : 1
                    }
                    MultiEffect {
                        anchors.fill: parent
                        source: miniLogo
                        visible: opacity > 0.01
                        opacity: parent.tinted ? 1 : 0
                        colorization: 1.0
                        colorizationColor: parent.tint
                    }
                }
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: index === 1 ? 20 : 8
                        height: 8; radius: 4
                        color: index === 1 ? root.pPrimary
                            : root.alpha(root.pTextVar, 0.55)
                        Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
                    }
                }
            }
        }
        // centro: analisador mini
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            height: bar.flat && !bar.islands ? parent.height : bar.thick - 10
            width: Math.min(220, parent.width * 0.34)
            radius: bar.rad
            color: bar.flat && !bar.islands ? "transparent"
                : root.alpha(root.capsuleCol, root.barOptFor("opacity"))
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            Row {
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: 28
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3; radius: 2
                        height: 4 + 16 * Math.abs(Math.sin(index * 0.55))
                            * (0.45 + 0.55 * Math.sin(index * 0.13 + 1))
                        color: root.analyzerColor(
                            height / 22)
                    }
                }
            }
        }
        // grupo direito
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: root.barOptFor("sideMargin") * parent.width / 1600
            anchors.verticalCenter: parent.verticalCenter
            height: bar.flat && !bar.islands ? parent.height : bar.thick - 10
            width: rightRow.implicitWidth + 20
            radius: bar.rad
            color: bar.flat && !bar.islands ? "transparent" : bar.bgCol
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            Row {
                id: rightRow
                anchors.centerIn: parent
                spacing: Math.max(5, root.barOptFor("spacing"))
                Repeater {
                    model: ["\uf1eb", "\uf028", "\uf240", "\uf0f3"]
                    Icon {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: modelData
                        color: root.pText
                        font.pixelSize: 11
                    }
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Config.clockFormat === "12" ? "12:34 PM" : "12:34"
                    font.pixelSize: Design.textSmall
                    font.weight: Design.weightLabel
                    color: root.pText
                }
            }
        }
    }

    component MiniMenu: Rectangle {
        id: menu
        radius: Math.min(Config.panelRadius, 28)
        color: root.panelCol
        border.width: 1
        border.color: Design.hairline
        Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Design.space12
            spacing: Design.space8
            RowLayout {
                spacing: Design.space8
                Rectangle {
                    width: 26; height: 26; radius: 13
                    color: root.pPrimary
                    Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
                }
                ColumnLayout {
                    spacing: 3
                    SkeletonLine { width: 74; tint: root.pText }
                    SkeletonLine { width: 48 }
                }
            }
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    Layout.fillWidth: true
                    height: 24
                    radius: Design.radiusSm
                    color: index === 0
                        ? root.alpha(root.pPrimary, 0.22)
                        : root.alpha(root.pText, 0.05)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Design.space8
                        anchors.rightMargin: Design.space8
                        spacing: Design.space8
                        Rectangle {
                            width: 14; height: 14; radius: 4
                            color: index === 0 ? root.pPrimary
                                : root.alpha(root.pTextVar, 0.5)
                        }
                        SkeletonLine {
                            Layout.fillWidth: true
                            tint: index === 0 ? root.pText : root.pTextVar
                        }
                    }
                }
            }
            Row {
                spacing: Design.space6
                Repeater {
                    model: [root.pPrimary, root.pSecondary, root.pTertiary]
                    Rectangle {
                        required property color modelData
                        width: 34; height: 16; radius: 8
                        color: root.alpha(modelData, 0.85)
                    }
                }
            }
        }
    }

    // ---------- analisador ----------
    function analyzerColor(t) {
        const stops = root.aColorMode === "tema"
            ? [[0, pSecondary], [0.5, pPrimary], [1, pTertiary]]
            : root.aColorMode === "custom"
            ? [[0, Qt.color(Config.analyzerColors.low)],
               [0.5, Qt.color(Config.analyzerColors.mid)],
               [1, Qt.color(Config.analyzerColors.high)]]
            : [[0, Qt.color("#00e68a")], [0.25, Qt.color("#00d5ff")],
               [0.45, Qt.color("#1e3cff")], [0.62, Qt.color("#6a00ff")],
               [0.78, Qt.color("#ff00c8")], [0.9, Qt.color("#ff1a1a")],
               [1, Qt.color("#ff5a00")]]
        const x = Math.max(0, Math.min(1, t))
        for (let i = 1; i < stops.length; i++) {
            if (x <= stops[i][0]) {
                const a = stops[i - 1], b = stops[i]
                return mix(a[1], b[1], (x - a[0]) / Math.max(0.001, b[0] - a[0]))
            }
        }
        return stops[stops.length - 1][1]
    }
    readonly property string analyzerBg: analyzerBgOverride !== ""
        ? analyzerBgOverride
        : Config.analyzerBackground === "automatico"
        ? (Theme.light ? "transparente" : "preto") : Config.analyzerBackground

    // ---------- modos ----------
    // shell: barra + janela com borda + menu, sobre o wallpaper
    Item {
        anchors.fill: parent
        visible: root.mode === "shell"
        MiniBar { }
        Rectangle { // janela de app com a borda configurada
            x: parent.width * 0.06
            y: Config.barPosition === "bottom" ? 14 : 52
            width: parent.width * 0.46
            height: parent.height - 68
            radius: Design.radiusMd
            color: root.alpha(root.pSurface, 0.96)
            border.width: Config.sysBorderMode === "sem"
                || Config.sysBorderMode === "sistema"
                ? 1 : Math.max(1, Config.sysBorderSize)
            border.color: Config.sysBorderMode === "fixa"
                ? Config.sysBorderColor
                : Config.sysBorderMode === "tema" ? root.pPrimary
                : Design.hairline
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Design.space10
                spacing: Design.space6
                Row {
                    spacing: 5
                    Repeater {
                        model: [root.pTertiary, root.pSecondary, root.pPrimary]
                        Rectangle {
                            required property color modelData
                            width: 9; height: 9; radius: 5
                            color: modelData
                        }
                    }
                }
                SkeletonLine { Layout.fillWidth: true; tint: root.pText }
                SkeletonLine { width: parent.width * 0.7 }
                SkeletonLine { width: parent.width * 0.5 }
            }
        }
        MiniMenu {
            x: parent.width * 0.58
            y: Config.barPosition === "bottom" ? 12 : 48
            width: Math.min(230, parent.width * 0.36)
            height: parent.height - 62
        }
    }

    // bar: so a barra, grande, sobre o wallpaper
    Item {
        anchors.fill: parent
        visible: root.mode === "bar"
        MiniBar { }
        MiniMenu {
            visible: Config.barPosition !== "bottom"
            x: parent.width * 0.04
            y: 58
            width: 180; height: 52
            opacity: 0.92
        }
    }

    // panel: material do menu sobre o wallpaper real
    Item {
        anchors.fill: parent
        visible: root.mode === "panel"
        MiniMenu {
            anchors.centerIn: parent
            width: Math.min(320, parent.width * 0.52)
            height: parent.height - 28
        }
    }

    // desktop: widget de relogio no estilo escolhido
    Item {
        anchors.fill: parent
        visible: root.mode === "desktop"
        Rectangle {
            id: deskWidget
            anchors.centerIn: parent
            width: Math.min(300, parent.width * 0.5)
            height: parent.height - 36
            radius: root.desktopStyle === "minimalista"
                ? 0 : Config.panelRadius
            border.width: root.desktopStyle === "contorno" ? 1 : 0
            border.color: Design.hairline
            clip: true
            color: root.desktopStyle === "minimalista" ? "transparent"
                : root.desktopStyle === "solido"
                ? root.alpha(root.pSurface, 0.96)
                : root.desktopStyle === "contorno"
                ? root.alpha(root.pBg, 0.18)
                : root.desktopStyle === "colorido" ? "transparent"
                : root.alpha(root.pBg, Math.min(0.72, Config.panelOpacity))
            gradient: root.desktopStyle === "colorido" ? deskGrad : null
            Gradient {
                id: deskGrad
                orientation: Gradient.Horizontal
                GradientStop { position: 0
                    color: root.alpha(root.pPrimary, 0.42) }
                GradientStop { position: 1
                    color: root.alpha(root.pSecondary, 0.30) }
            }
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 2
                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: "12:34"
                    font.pixelSize: 34
                    font.weight: Design.weightStrong
                    color: root.pText
                }
                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: I18n.tr("Desktop")
                    font.pixelSize: Design.textCaption
                    color: root.pTextVar
                }
            }
        }
        Column { // icones da area de trabalho ao lado
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: Design.space12
            spacing: Design.space10
            Repeater {
                model: ["\uf07b", "\uf15c", "\uf001"]
                Column {
                    required property string modelData
                    spacing: 3
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 34; height: 34; radius: Design.radiusSm
                        color: root.alpha(root.panelCol, 0.85)
                        Icon {
                            anchors.centerIn: parent
                            glyph: modelData
                            color: root.pPrimary
                            font.pixelSize: 15
                        }
                    }
                    SkeletonLine {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 30
                    }
                }
            }
        }
    }

    // analyzer: forma e cores do estilo, fundo configurado
    Item {
        anchors.fill: parent
        visible: root.mode === "analyzer"
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 24,
                Math.max(260, Config.analyzerWidth * 0.9))
            height: 62
            radius: Math.min(root.barOptFor("radius"), 31)
            color: root.analyzerBg === "transparente" ? "transparent"
                : root.analyzerBg === "tema"
                ? root.alpha(root.capsuleCol,
                    Config.analyzerBgOpacity / 100)
                : root.alpha(Theme.analyzerBase,
                    Config.analyzerBgOpacity / 100)
            border.width: root.analyzerBg === "transparente" ? 1 : 0
            border.color: Design.hairline
            Label {
                anchors.left: parent.left
                anchors.leftMargin: Design.space10
                anchors.verticalCenter: parent.verticalCenter
                visible: Config.analyzerMeters
                text: "TP"
                font.pixelSize: Design.textMicro
                font.weight: Design.weightStrong
                color: root.analyzerColor(0.85)
            }
            Label {
                anchors.right: parent.right
                anchors.rightMargin: Design.space10
                anchors.verticalCenter: parent.verticalCenter
                visible: Config.analyzerMeters
                text: "LUFS"
                font.pixelSize: Design.textMicro
                font.weight: Design.weightStrong
                color: root.analyzerColor(0.3)
            }
            Row {
                id: specRow
                anchors.centerIn: parent
                spacing: root.aStyle === "fft" ? 1 : 2
                visible: root.aStyle !== "circular"
                    && root.aStyle !== "minimalista"
                Repeater {
                    model: 44
                    Item {
                        required property int index
                        width: root.aStyle === "pontos" ? 5 : 4
                        height: 48
                        readonly property real lvl: 0.18
                            + 0.82 * Math.abs(Math.sin(index * 0.42))
                            * (0.4 + 0.6 * Math.abs(Math.sin(index * 0.11 + 0.7)))
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: root.aStyle === "espelhado"
                                ? undefined : parent.bottom
                            anchors.verticalCenter: root.aStyle === "espelhado"
                                || root.aStyle === "pontos"
                                || root.aStyle === "ondas"
                                || root.aStyle === "linha"
                                || root.aStyle === "waveform"
                                ? parent.verticalCenter : undefined
                            width: parent.width
                            height: root.aStyle === "pontos" ? 5
                                : root.aStyle === "ondas"
                                || root.aStyle === "linha" ? 3
                                : Math.max(3, parent.height * parent.lvl
                                    * (root.aStyle === "espelhado" ? 0.92 : 1))
                            radius: width / 2
                            color: root.analyzerColor(parent.lvl)
                        }
                    }
                }
            }
            Item { // circular: pontos em anel
                anchors.centerIn: parent
                width: 54; height: 54
                visible: root.aStyle === "circular"
                Repeater {
                    model: 28
                    Rectangle {
                        required property int index
                        readonly property real ang: index / 28 * Math.PI * 2
                        readonly property real lvl: 0.3
                            + 0.7 * Math.abs(Math.sin(index * 0.6))
                        width: 4; height: 4; radius: 2
                        x: parent.width / 2 + Math.cos(ang) * (16 + 9 * lvl) - 2
                        y: parent.height / 2 + Math.sin(ang) * (16 + 9 * lvl) - 2
                        color: root.analyzerColor(lvl)
                    }
                }
            }
            Label {
                anchors.centerIn: parent
                visible: root.aStyle === "minimalista"
                text: "-14.0 LUFS · -1.0 TP"
                font.pixelSize: Design.textBody
                font.weight: Design.weightLabel
                color: root.pText
            }
        }
    }

    // apps: janela GTK + icones reais do tema + cursor
    Item {
        id: appsMode
        anchors.fill: parent
        visible: root.mode === "apps"
        property color gtkBg: root.pSurface
        property color gtkAccent: root.pPrimary
        property color gtkText: root.pText
        function parseGtk(text) {
            const get = name => {
                const m = text.match(new RegExp(
                    "@define-color\\s+" + name + "\\s+(#[0-9a-fA-F]{3,8})"))
                return m ? m[1] : ""
            }
            const bg = get("window_bg_color") || get("theme_bg_color")
                || get("bg_color")
            const ac = get("accent_bg_color") || get("theme_selected_bg_color")
                || get("accent_color")
            const fg = get("window_fg_color") || get("theme_fg_color")
                || get("fg_color")
            gtkBg = bg ? Qt.color(bg) : root.pSurface
            gtkAccent = ac ? Qt.color(ac) : root.pPrimary
            gtkText = fg ? Qt.color(fg) : root.pText
        }
        FileView {
            id: gtkCss
            path: ""
            onLoaded: appsMode.parseGtk(text())
            onLoadFailed: {
                if (path.indexOf("/.local/") >= 0)
                    path = "/usr/share/themes/" + root.gtkName
                        + "/gtk-4.0/gtk.css"
                else appsMode.parseGtk("")
            }
        }
        function loadGtk() {
            if (root.mode !== "apps") return
            gtkCss.path = Quickshell.env("HOME") + "/.local/share/themes/"
                + root.gtkName + "/gtk-4.0/gtk.css"
        }
        Component.onCompleted: loadGtk()
        Connections {
            target: root
            function onGtkNameChanged() { appsMode.loadGtk() }
        }
        Rectangle { // janela do app
            anchors.centerIn: parent
            width: Math.min(430, parent.width * 0.78)
            height: parent.height - 26
            radius: Design.radiusMd
            color: appsMode.gtkBg
            border.width: 1
            border.color: Design.hairline
            clip: true
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            ColumnLayout {
                anchors.fill: parent
                spacing: 0
                Rectangle { // headerbar
                    Layout.fillWidth: true
                    height: 34
                    color: root.mix(appsMode.gtkBg, appsMode.gtkText, 0.06)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Design.space10
                        anchors.rightMargin: Design.space10
                        spacing: Design.space8
                        Label {
                            text: root.gtkName
                            font.pixelSize: Design.textSmall
                            font.weight: Design.weightLabel
                            color: appsMode.gtkText
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Rectangle {
                            width: 52; height: 20; radius: 6
                            color: appsMode.gtkAccent
                            Label {
                                anchors.centerIn: parent
                                text: I18n.tr("Aplicar")
                                font.pixelSize: Design.textMicro
                                color: "#ffffff"
                            }
                        }
                        Repeater {
                            model: 3
                            Rectangle {
                                width: 11; height: 11; radius: 6
                                color: root.alpha(appsMode.gtkText, 0.35)
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0
                    Rectangle { // sidebar
                        Layout.fillHeight: true
                        width: 104
                        color: root.mix(appsMode.gtkBg, appsMode.gtkText, 0.04)
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Design.space8
                            spacing: Design.space6
                            Repeater {
                                model: 4
                                Rectangle {
                                    required property int index
                                    Layout.fillWidth: true
                                    height: 22
                                    radius: 6
                                    color: index === 0
                                        ? root.alpha(appsMode.gtkAccent, 0.28)
                                        : "transparent"
                                    SkeletonLine {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 52
                                        tint: appsMode.gtkText
                                    }
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: Design.space12
                        spacing: Design.space10
                        Row { // icones reais do tema sob o mouse/aplicado
                            spacing: Design.space12
                            Repeater {
                                model: ["firefox", "org.gnome.Nautilus",
                                    "spotify", "kitty", "mpv",
                                    "preferences-system"]
                                IconProbe {
                                    required property string modelData
                                    iconName: modelData
                                    themeName: root.iconName
                                    size: 34
                                }
                            }
                        }
                        Label {
                            text: I18n.tr("Ícones") + " · " + root.iconName
                            font.pixelSize: Design.textCaption
                            color: root.alpha(appsMode.gtkText, 0.75)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        RowLayout {
                            spacing: Design.space8
                            Canvas { // seta do cursor (o arquivo e binario)
                                width: 18; height: 24
                                onPaint: {
                                    const c = getContext("2d")
                                    c.clearRect(0, 0, width, height)
                                    c.beginPath()
                                    c.moveTo(2, 1); c.lineTo(2, 19)
                                    c.lineTo(7, 14.5); c.lineTo(10, 22)
                                    c.lineTo(13, 20.5); c.lineTo(10, 13.5)
                                    c.lineTo(16, 13.5); c.closePath()
                                    c.fillStyle = String(appsMode.gtkText)
                                    c.fill()
                                    c.strokeStyle = String(appsMode.gtkBg)
                                    c.lineWidth = 1.2
                                    c.stroke()
                                }
                                Connections {
                                    target: appsMode
                                    function onGtkTextChanged() { parent.requestPaint() }
                                }
                            }
                            Label {
                                text: "Cursor · " + root.cursorName
                                font.pixelSize: Design.textCaption
                                color: root.alpha(appsMode.gtkText, 0.75)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }
    }

    component IconProbe: Item {
        id: probe
        property string iconName: ""
        property string themeName: ""
        property int size: 34
        width: size; height: size
        property int attempt: 0
        readonly property var candidates: {
            const home = Quickshell.env("HOME")
            const bases = [home + "/.local/share/icons/" + themeName,
                           "/usr/share/icons/" + themeName]
            const dirs = ["scalable/apps", "48x48/apps", "64x64/apps",
                "apps/scalable", "apps/48", "apps/64", "128x128/apps",
                "apps/128", "32x32/apps", "apps/32"]
            const out = []
            for (const b of bases)
                for (const d of dirs) {
                    out.push("file://" + b + "/" + d + "/" + iconName + ".svg")
                    out.push("file://" + b + "/" + d + "/" + iconName + ".png")
                }
            return out
        }
        onThemeNameChanged: attempt = 0
        onIconNameChanged: attempt = 0
        Image {
            anchors.fill: parent
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 68; sourceSize.height: 68
            source: root.mode !== "apps" ? ""
                : probe.attempt < probe.candidates.length
                ? probe.candidates[probe.attempt]
                : Quickshell.iconPath(probe.iconName,
                    "application-x-executable")
            onStatusChanged: {
                if (status === Image.Error
                        && probe.attempt < probe.candidates.length)
                    probe.attempt++
            }
        }
    }

    // spotify: mock do Sirius Editorial com densidade/cantos/fonte
    Item {
        id: spMode
        anchors.fill: parent
        visible: root.mode === "spotify"
        readonly property var sp: Config.sysSpicetifyFollow
            ? root.pal : Theme.presetById("sirius-noite")
        readonly property color spBg: root.col(sp.background, "#121318")
        readonly property color spSurf: root.col(sp.surface, "#1a1b21")
        readonly property color spText: root.col(sp.text, "#e3e2e9")
        readonly property color spSub: root.col(sp.textVariant, "#c5c6d0")
        readonly property color spPrimary: root.col(sp.primary, "#b2c5ff")
        readonly property string spStyle: root.spotifyStyleOverride !== ""
            ? root.spotifyStyleOverride : Config.sysSpicetifyStyle
        readonly property string spCorners: root.spotifyCornersOverride !== ""
            ? root.spotifyCornersOverride : Config.sysSpicetifyCorners
        readonly property string spFontId: root.spotifyFontOverride !== ""
            ? root.spotifyFontOverride : Config.sysSpicetifyFont
        readonly property int spRadius: spCorners === "retos" ? 2 : 10
        readonly property int spPad: spStyle === "compacto" ? 7
            : spStyle === "arejado" ? 16 : 11
        readonly property string spFont: spFontId === "inter"
            ? "Inter" : spFontId === "space-grotesk"
            ? "Space Grotesk" : "Geist"
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(470, parent.width * 0.86)
            height: parent.height - 22
            radius: Design.radiusMd
            color: spMode.spBg
            border.width: 1
            border.color: Design.hairline
            clip: true
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            ColumnLayout {
                anchors.fill: parent
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0
                    Rectangle { // sidebar
                        Layout.fillHeight: true
                        width: 108
                        color: root.mix(spMode.spBg,
                            Theme.lum(String(spMode.sp.background || "#121318")) > 0.55
                            ? Qt.color("#ffffff") : Qt.color("#000000"), 0.35)
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: spMode.spPad
                            spacing: Design.space8
                            Label {
                                text: "Spotify"
                                font.family: spMode.spFont
                                font.pixelSize: Design.textBodyLg
                                font.weight: Design.weightStrong
                                color: spMode.spText
                            }
                            Repeater {
                                model: 4
                                SkeletonLine {
                                    width: 58 - index * 7
                                    tint: spMode.spSub
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: spMode.spPad
                        spacing: Design.space8
                        Label {
                            text: "Sirius Editorial"
                            font.family: spMode.spFont
                            font.pixelSize: Design.textTitle
                            font.weight: Design.weightStrong
                            color: spMode.spText
                        }
                        Row {
                            spacing: Design.space8
                            Repeater {
                                model: 4
                                Rectangle {
                                    required property int index
                                    width: 62; height: 74
                                    radius: spMode.spRadius
                                    color: root.mix(spMode.spBg,
                                        spMode.spText, 0.05)
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 7
                                        spacing: 5
                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 36
                                            radius: spMode.spRadius
                                            color: [spMode.spPrimary,
                                                spMode.spSub,
                                                root.pTertiary,
                                                spMode.spSurf][index]
                                        }
                                        SkeletonLine {
                                            Layout.fillWidth: true
                                            tint: spMode.spText
                                        }
                                        SkeletonLine {
                                            width: 30
                                            tint: spMode.spSub
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle { // player
                    Layout.fillWidth: true
                    height: 44
                    color: root.mix(root.mix(spMode.spBg,
                        spMode.spSurf, 0.65), spMode.spText, 0.035)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Design.space10
                        anchors.rightMargin: Design.space10
                        spacing: Design.space10
                        Rectangle {
                            width: 30; height: 30
                            radius: spMode.spRadius
                            color: spMode.spPrimary
                        }
                        ColumnLayout {
                            spacing: 4
                            SkeletonLine {
                                width: 84
                                tint: spMode.spText
                            }
                            SkeletonLine {
                                width: 52
                                tint: spMode.spSub
                            }
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            width: 30; height: 30; radius: 15
                            color: spMode.spText
                            Icon {
                                anchors.centerIn: parent
                                glyph: "\uf04b"
                                color: spMode.spBg
                                font.pixelSize: 11
                            }
                        }
                        Rectangle {
                            width: 110; height: 4; radius: 2
                            color: root.alpha(spMode.spSub, 0.4)
                            Rectangle {
                                width: parent.width * 0.42
                                height: parent.height
                                radius: 2
                                color: spMode.spText
                            }
                        }
                    }
                }
            }
        }
    }
}
