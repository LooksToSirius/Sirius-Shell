import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../config"
import "../../components"
import "../../services"

// Widget do desktop (referencia Pentad/Zenith): cada tipo tem identidade
// propria — layout, tipografia e decoracao unicos, sem card generico com
// cabecalho igual pra todos. A superficie (5 estilos) e compartilhada;
// o conteudo nao. Arrastar/redimensionar/menu sao do Desktop.qml.
Item {
    id: root
    property string uid: ""
    property string type: "clock"
    property string styleId: "vidro"
    property bool editMode: false
    property string noteText: ""
    signal dragPressed(real x, real y)
    signal dragMoved(real x, real y)
    signal dragReleased()
    signal contextMenu(real x, real y)
    signal noteEdited(string text)

    readonly property bool compact: height < 150
    // Minimalista (dashboard pra print): tipografia centralizada
    // direto no wallpaper, sem decoracao nem movimento chamando
    // atencao; os outros estilos mantem a identidade de sempre.
    readonly property bool minimal: styleId === "minimalista"
    readonly property color base: Config.themeSource === "wallpaper" && !Theme.light
        ? Qt.rgba(3/255, 3/255, 8/255, 1) : Theme.background

    // ---------- superficie compartilhada (5 estilos) ----------
    Rectangle {
        id: card
        anchors.fill: parent
        radius: root.styleId === "minimalista" ? 0 : Config.panelRadius
        Behavior on radius { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
        border.width: root.styleId === "contorno" ? 1 : 0
        border.color: Design.hairline
        Behavior on border.color { ColorAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
        clip: true
        color: {
            if (root.styleId === "minimalista") return "transparent"
            if (root.styleId === "solido")
                return Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.96)
            if (root.styleId === "contorno")
                return Qt.rgba(root.base.r, root.base.g, root.base.b, 0.18)
            if (root.styleId === "colorido") return "transparent"
            return Qt.rgba(root.base.r, root.base.g, root.base.b,
                           Math.min(0.72, Config.panelOpacity))
        }
        gradient: root.styleId === "colorido" ? colorGrad : null
        Gradient {
            id: colorGrad
            orientation: Gradient.Horizontal
            GradientStop { position: 0
                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.42) }
            GradientStop { position: 1
                color: Qt.rgba(Theme.secondary.r, Theme.secondary.g, Theme.secondary.b, 0.30) }
        }
        Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
        // Brilho de vidro: luz caindo do topo, some no minimalista
        Rectangle {
            anchors.fill: parent
            visible: opacity > 0.01
            opacity: root.styleId !== "minimalista" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            gradient: Gradient {
                GradientStop { position: 0; color: Design.veil(0.055) }
                GradientStop { position: 0.45; color: "transparent" }
            }
        }
        // Realce sutil no hover / modo edicao (sem borda colorida).
        // No minimalista nao ha veu nenhum fora da edicao: o print
        // mostra so a tipografia sobre o wallpaper.
        Rectangle {
            anchors.fill: parent
            color: Design.surface1
            opacity: root.minimal ? (root.editMode ? 0.4 : 0)
                : dragArea.containsMouse || root.editMode ? 1 : 0.4
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) root.contextMenu(mouse.x, mouse.y)
            else root.dragPressed(mouse.x, mouse.y)
        }
        onPositionChanged: mouse => {
            if (pressedButtons & Qt.LeftButton) root.dragMoved(mouse.x, mouse.y)
        }
        onReleased: mouse => {
            if (mouse.button === Qt.LeftButton) root.dragReleased()
        }
    }

    Loader {
        anchors.fill: parent
        clip: true
        sourceComponent: {
            switch (root.type) {
            case "weather": return weatherComp
            case "media": return mediaComp
            case "system": return systemComp
            case "calendar": return calendarComp
            case "notes": return notesComp
            case "analyzer": return analyzerComp
            case "moon": return moonComp
            case "cmatrix": return cmatrixComp
            case "pipes": return pipesComp
            case "fetch": return fetchComp
            case "htop": return htopComp
            default: return clockComp
            }
        }
    }

    // ================= Relogio — tipografia gigante + trilho de segundos
    Component {
        id: clockComp
        Item {
            id: ck
            SystemClock { id: clock; precision: SystemClock.Seconds }
            readonly property int secs: clock.date.getSeconds()
            // Bloco grande (tela inicial) = digitos gigantes de
            // verdade; bloco comum fica no tamanho de sempre.
            readonly property real digitSize: (root.compact ? 48
                : Math.max(64, Math.min(150, Math.min(root.width * 0.23,
                                       root.height * 0.56)))) * Config.fontScale
            readonly property string greeting: {
                const h = clock.date.getHours()
                return h < 6 ? I18n.tr("Boa noite")
                     : h < 12 ? I18n.tr("Bom dia")
                     : h < 18 ? I18n.tr("Boa tarde") : I18n.tr("Boa noite")
            }
            // Dia da semana fantasma ao fundo (some no minimalista)
            Label {
                visible: !root.minimal
                anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.rightMargin: 34; anchors.bottomMargin: -26
                text: I18n.locale.dayName(clock.date.getDay(),
                        Locale.ShortFormat).replace(".", "").toUpperCase()
                font.pixelSize: Math.min(150, root.width * 0.2) * Config.fontScale
                font.weight: Font.Black
                color: Design.ink; opacity: 0.05
            }
            Column {
                anchors.left: root.minimal ? undefined : parent.left
                anchors.bottom: root.minimal ? undefined : parent.bottom
                anchors.horizontalCenter: root.minimal
                    ? parent.horizontalCenter : undefined
                anchors.verticalCenter: root.minimal
                    ? parent.verticalCenter : undefined
                anchors.leftMargin: Design.space20
                anchors.bottomMargin: Design.space16
                spacing: 0
                Row {
                    anchors.horizontalCenter: root.minimal
                        ? parent.horizontalCenter : undefined
                    spacing: Design.space8
                    Rectangle {
                        width: 7; height: 7; radius: 3.5; color: Design.accent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Label {
                        text: ck.greeting.toUpperCase()
                        color: Design.accent
                        font.pixelSize: Design.textCaption
                        font.weight: Font.Bold; font.letterSpacing: 2.2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                Row {
                    spacing: 0
                    Label {
                        text: Qt.formatDateTime(clock.date, "HH")
                        font.pixelSize: ck.digitSize
                        font.weight: Font.Light
                    }
                    Label {
                        text: ":"
                        color: Design.accent
                        font.pixelSize: ck.digitSize
                        font.weight: Font.Light
                        // Minimalista: dois-pontos firmes, o print
                        // nunca pega a piscada pela metade
                        opacity: root.minimal || ck.secs % 2 === 0 ? 1 : 0.3
                        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    }
                    Label {
                        text: Qt.formatDateTime(clock.date, "mm")
                        font.pixelSize: ck.digitSize
                        font.weight: Font.Light
                    }
                }
                Label {
                    anchors.horizontalCenter: root.minimal
                        ? parent.horizontalCenter : undefined
                    text: I18n.dateString(clock.date)
                    color: Design.muted; font.pixelSize: Design.textBody
                    font.capitalization: Font.Capitalize
                }
            }
            // Trilho vertical de segundos na borda direita
            // (some no minimalista: nada se mexendo no print)
            Item {
                visible: !root.minimal
                anchors.right: parent.right; anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.rightMargin: Design.space16
                anchors.topMargin: Design.space20
                anchors.bottomMargin: Design.space16
                width: 14
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top; anchors.bottom: secLabel.top
                    anchors.bottomMargin: Design.space8
                    width: 3; radius: 1.5; color: Design.trackBg
                    Rectangle {
                        anchors.fill: parent
                        radius: 1.5; color: Design.accent
                        transformOrigin: Item.Bottom
                        scale: (ck.secs + 1) / 60
                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    }
                }
                Label {
                    id: secLabel
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: Qt.formatDateTime(clock.date, "ss")
                    color: Design.muted
                    font.pixelSize: Design.textCaption
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    // ================= Clima — temperatura gigante, brilho de sol, horas
    Component {
        id: weatherComp
        Item {
            id: w
            property string temp: "--"
            property string feels: ""
            property string cond: Config.weatherCity ? I18n.tr("Carregando…") : I18n.tr("Sem dados")
            property string humidity: ""
            property string wind: ""
            property string glyph: "\uf0c2"
            property var hours: []
            function glyphFor(code) {
                const c = Number(code)
                if (c === 113) return "\uf185"
                if (c === 116) return "\uf0c2"
                if (c === 119 || c === 122) return "\uf0c2"
                if (c === 143 || c === 248 || c === 260) return "\uf0c2"
                if (c === 200 || c === 386 || c === 389 || c === 392 || c === 395)
                    return "\uf0e7"
                if ([176,263,266,293,296,299,302,305,308,353,356,359]
                        .indexOf(c) >= 0) return "\uf043"
                return "\uf2dc"
            }
            Process {
                id: proc
                command: ["curl", "-s", "--max-time", "8",
                    "wttr.in/" + encodeURIComponent(Config.weatherCity)
                    + "?format=j1&lang="
                    + (Config.language === "pt-BR" ? "pt" : Config.language)]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const j = JSON.parse(text)
                            const c = j.current_condition[0]
                            w.temp = c.temp_C + "°"
                            w.feels = c.FeelsLikeC + "°"
                            const langKey = "lang_"
                                + (Config.language === "pt-BR" ? "pt" : Config.language)
                            w.cond = (c[langKey] && c[langKey][0].value)
                                || c.weatherDesc[0].value
                            w.humidity = c.humidity + "%"
                            w.wind = c.windspeedKmph + " km/h"
                            w.glyph = w.glyphFor(c.weatherCode)
                            // proximas horas da previsao
                            const nowH = new Date().getHours()
                            const out = []
                            for (const day of j.weather) {
                                for (const hh of day.hourly) {
                                    const hour = Math.floor(Number(hh.time) / 100)
                                    if (out.length === 0 && hour <= nowH
                                            && day === j.weather[0]) continue
                                    out.push({ label: hour + "h",
                                               temp: Number(hh.tempC) })
                                    if (out.length >= 4) break
                                }
                                if (out.length >= 4) break
                            }
                            w.hours = out
                        } catch (e) { w.cond = I18n.tr("Sem dados") }
                    }
                }
            }
            Timer { interval: 30 * 60 * 1000; repeat: true
                    running: Config.desktopEnabled
                    triggeredOnStart: true; onTriggered: if (Config.weatherCity) proc.running = true }
            Connections { target: Config
                function onWeatherCityChanged() {
                    w.cond = Config.weatherCity ? I18n.tr("Carregando…") : I18n.tr("Sem dados")
                    if (Config.weatherCity) proc.running = true }
                function onLanguageChanged() { if (Config.weatherCity) proc.running = true } }
            // Halo de luz no canto superior direito (some no minimalista)
            Rectangle {
                visible: !root.minimal
                width: 190; height: 190; radius: 95
                anchors.right: parent.right; anchors.top: parent.top
                anchors.rightMargin: -70; anchors.topMargin: -90
                color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g,
                               Theme.tertiary.b, 0.14)
            }
            Rectangle {
                visible: !root.minimal
                width: 110; height: 110; radius: 55
                anchors.right: parent.right; anchors.top: parent.top
                anchors.rightMargin: -30; anchors.topMargin: -50
                color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g,
                               Theme.tertiary.b, 0.12)
            }
            Column {
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: root.minimal ? undefined : parent.top
                anchors.bottom: root.minimal ? undefined : parent.bottom
                anchors.verticalCenter: root.minimal
                    ? parent.verticalCenter : undefined
                anchors.margins: Design.space16
                spacing: 0
                Row {
                    anchors.horizontalCenter: root.minimal
                        ? parent.horizontalCenter : undefined
                    width: root.minimal ? cityLabel.implicitWidth
                                        : parent.width
                    Label {
                        id: cityLabel
                        text: Config.weatherCity ? Config.weatherCity.toUpperCase() : I18n.tr("Cidade").toUpperCase()
                        color: Design.muted
                        font.pixelSize: Design.textCaption
                        font.weight: Font.Bold; font.letterSpacing: 2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Item { visible: !root.minimal
                           width: parent.width - 150; height: 1 }
                    Rectangle {
                        visible: !root.minimal
                        width: 34; height: 34; radius: 17
                        color: Design.activeBg
                        Icon { glyph: w.glyph; color: Design.accent
                               anchors.centerIn: parent; font.pixelSize: 16 }
                    }
                }
                Row {
                    anchors.horizontalCenter: root.minimal
                        ? parent.horizontalCenter : undefined
                    spacing: Design.space12
                    Label {
                        text: w.temp
                        font.pixelSize: (root.compact ? 40
                            : root.minimal ? 64 : 54) * Config.fontScale
                        font.weight: Font.Light
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Label { text: w.cond; font.pixelSize: Design.textBody
                                font.weight: Font.DemiBold
                                width: 120; wrapMode: Text.Wrap
                                maximumLineCount: 2; elide: Text.ElideRight }
                        Label {
                            text: I18n.tr("Sensação") + " " + w.feels
                            color: Design.muted; font.pixelSize: Design.textSmall
                            visible: w.feels !== ""
                        }
                    }
                }
                // Chips e horas somem no minimalista: so cidade,
                // temperatura e condicao, com respiro em volta
                Row {
                    visible: !root.minimal
                    spacing: Design.space8
                    topPadding: Design.space8
                    Repeater {
                        model: [
                            { glyph: "\uf043", text: w.humidity,
                              label: I18n.tr("Umidade") },
                            { glyph: "", text: I18n.tr("Vento") + " " + w.wind,
                              label: I18n.tr("Vento") }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: chipRow.width + Design.space12 * 2
                            height: 26; radius: Design.radiusPill
                            color: Design.surface2
                            visible: modelData.text !== ""
                            Row {
                                id: chipRow
                                anchors.centerIn: parent; spacing: Design.space4
                                Icon { glyph: modelData.glyph; color: Design.accent
                                       visible: modelData.glyph !== ""
                                       font.pixelSize: 11
                                       anchors.verticalCenter: parent.verticalCenter }
                                Label { text: modelData.text
                                        font.pixelSize: Design.textSmall
                                        font.weight: Font.DemiBold
                                        anchors.verticalCenter: parent.verticalCenter }
                            }
                        }
                    }
                }
                Item { width: 1; height: root.minimal ? 0 : Design.space8 }
                // Previsao das proximas horas
                Row {
                    width: parent.width
                    visible: !root.minimal && !root.compact && w.hours.length > 0
                    Repeater {
                        model: w.hours
                        delegate: Column {
                            required property var modelData
                            required property int index
                            width: parent.width / Math.max(1, w.hours.length)
                            spacing: 2
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.temp + "°"
                                font.pixelSize: Design.textSmall
                                font.weight: Font.DemiBold
                                color: index === 0 ? Design.accent : Design.ink
                            }
                            Item {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 22; height: 20
                                Rectangle {
                                    anchors.fill: parent; radius: 3
                                    color: index === 0 ? Design.accent : Design.trackBg
                                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                    transformOrigin: Item.Bottom
                                    scale: Math.max(0.2, Math.min(1,
                                        (4 + Math.max(0, modelData.temp - 15) * 0.8) / 20))
                                    Behavior on scale { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
                                }
                            }
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: Design.faint
                                font.pixelSize: Design.textCaption
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= Midia — disco girando sobre a capa desfocada
    Component {
        id: mediaComp
        Item {
            id: m
            readonly property var player: PlayerService.player
            readonly property bool playing: player && player.isPlaying
            property real pos: 0
            function fmt(s) {
                if (!s || s < 0) return "0:00"
                const t = Math.floor(s)
                return Math.floor(t / 60) + ":"
                    + String(t % 60).padStart(2, "0")
            }
            Timer { interval: 1000; repeat: true
                    running: m.player !== null && Config.desktopEnabled
                    triggeredOnStart: true
                    onTriggered: m.pos = m.player ? m.player.position : 0 }
            // Capa desfocada de fundo
            Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                source: m.player && m.player.trackArtUrl
                    ? m.player.trackArtUrl : ""
                asynchronous: true
                sourceSize.width: 512 // capa sob blur 0.85 nao precisa nativa
                opacity: source !== "" ? 0.32 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                layer.enabled: true
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.85; blurMax: 48 }
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0
                        color: Qt.rgba(root.base.r, root.base.g, root.base.b, 0.55) }
                    GradientStop { position: 1
                        color: Qt.rgba(root.base.r, root.base.g, root.base.b, 0.78) }
                }
            }
            Row {
                anchors.fill: parent
                anchors.margins: Design.space16
                spacing: Design.space16
                // Disco de vinil
                Item {
                    id: disc
                    width: Math.min(parent.height, 132); height: width
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        anchors.fill: parent; radius: width / 2
                        color: Qt.rgba(0, 0, 0, 0.55)
                        border.width: 1; border.color: Design.hairline
                    }
                    Item {
                        id: discSpin
                        anchors.fill: parent
                        // paused (nao running): pausar a musica ou
                        // trocar pra minimalista congela o angulo;
                        // running=false reiniciaria do 0 com salto.
                        // Desktop desligado tambem pausa: loop
                        // decorativo nao roda invisivel.
                        RotationAnimation on rotation {
                            from: 0; to: 360; duration: 14000
                            loops: Animation.Infinite
                            running: true
                            paused: !(m.playing && Motion.continuous
                                      && Config.desktopEnabled)
                        }
                        Image {
                            anchors.fill: parent
                            anchors.margins: 7
                            fillMode: Image.PreserveAspectCrop
                            source: m.player && m.player.trackArtUrl
                                ? m.player.trackArtUrl : ""
                            asynchronous: true
                            sourceSize.width: 264
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                maskEnabled: true; maskSource: discMask }
                            Item {
                                id: discMask
                                width: disc.width - 14; height: width
                                layer.enabled: true; visible: false
                                Rectangle { anchors.fill: parent
                                            radius: width / 2; color: "white" }
                            }
                        }
                        Icon {
                            glyph: "\uf001"; color: Design.faint
                            anchors.centerIn: parent; font.pixelSize: 26
                            visible: !m.player || !m.player.trackArtUrl
                        }
                        // Sulcos do vinil
                        Repeater {
                            model: [0.86, 0.72, 0.58]
                            delegate: Rectangle {
                                required property real modelData
                                anchors.centerIn: parent
                                width: disc.width * modelData; height: width
                                radius: width / 2; color: "transparent"
                                border.width: 1
                                border.color: Design.veil(0.07)
                            }
                        }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 26; height: 26; radius: 13
                        color: Design.accent
                        Rectangle {
                            anchors.centerIn: parent
                            width: 7; height: 7; radius: 3.5
                            color: root.base
                        }
                    }
                }
                Column {
                    width: parent.width - disc.width - Design.space16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Design.space8
                    Label {
                        text: (m.player && m.player.identity
                               ? m.player.identity : I18n.tr("Mídia")).toUpperCase()
                        color: Design.accent
                        font.pixelSize: Design.textCaption
                        font.weight: Font.Bold; font.letterSpacing: 2
                    }
                    Label {
                        width: parent.width; elide: Text.ElideRight
                        maximumLineCount: 2; wrapMode: Text.Wrap
                        text: m.player ? (m.player.trackTitle || I18n.tr("Nada tocando"))
                                       : I18n.tr("Nada tocando")
                        font.pixelSize: Design.textHeading
                        font.weight: Font.DemiBold
                    }
                    Label {
                        width: parent.width; elide: Text.ElideRight
                        text: m.player ? (m.player.trackArtist || "") : ""
                        color: Design.muted; font.pixelSize: Design.textBody
                        visible: text !== ""
                    }
                    Item { width: 1; height: Design.space4 }
                    // Progresso com tempos
                    Column {
                        width: parent.width; spacing: 3
                        Rectangle {
                            width: parent.width; height: 5; radius: 2.5
                            color: Design.trackBg
                            Rectangle {
                                height: parent.height; radius: 2.5
                                color: Design.accent
                                width: parent.width; transformOrigin: Item.Left
                                scale: m.player && m.player.length > 0
                                    ? Math.min(1, m.pos / m.player.length) : 0
                                Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - 11,
                                    parent.width * (m.player && m.player.length > 0
                                        ? Math.min(1, m.pos / m.player.length) : 0) - 5.5))
                                width: 11; height: 11; radius: 5.5
                                color: Design.ink
                                visible: opacity > 0.01
                                opacity: m.player !== null ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                            }
                        }
                        Row {
                            width: parent.width
                            Label { text: m.fmt(m.pos); color: Design.muted
                                    font.pixelSize: Design.textCaption }
                            Item { width: parent.width - 76; height: 1 }
                            Label {
                                text: m.player ? m.fmt(m.player.length) : "0:00"
                                color: Design.faint
                                font.pixelSize: Design.textCaption
                            }
                        }
                    }
                    // Transporte em pilula
                    Rectangle {
                        width: transport.width + Design.space16
                        height: 44; radius: Design.radiusPill
                        color: Design.surface2
                        Row {
                            id: transport
                            anchors.centerIn: parent
                            spacing: Design.space8
                            Repeater {
                                model: ["\uf048",
                                        m.playing ? "\uf04c" : "\uf04b",
                                        "\uf051"]
                                delegate: Item {
                                    required property string modelData
                                    required property int index
                                    width: index === 1 ? 38 : 32
                                    height: index === 1 ? 38 : 32
                                    anchors.verticalCenter: parent.verticalCenter
                                    Rectangle {
                                        anchors.fill: parent; radius: width / 2
                                        visible: index === 1
                                        color: btnArea.containsMouse
                                            ? Design.activeBgStrong : Design.accent
                                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                    }
                                    Icon {
                                        glyph: modelData
                                        anchors.centerIn: parent
                                        color: index === 1 ? Design.onAccent
                                            : btnArea.containsMouse
                                                ? Design.accent : Design.ink
                                        font.pixelSize: index === 1 ? 15 : 13
                                        scale: btnArea.pressed ? Motion.pressScale : btnArea.containsMouse ? Motion.hoverScale : 1
                                        Behavior on scale { NumberAnimation { duration: btnArea.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                                    }
                                    MouseArea {
                                        id: btnArea; anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: {
                                            if (!m.player) return
                                            if (index === 0) m.player.previous()
                                            else if (index === 1) m.player.togglePlaying()
                                            else m.player.next()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= Sistema — medidores radiais
    Component {
        id: systemComp
        Item {
            id: s
            property real cpu: -1   // -1 = ainda sem delta, mostra —
            property real ram: 0
            property real prevTotal: -1
            property real prevIdle: -1
            property string uptime: ""
            property string load: ""
            property string procs: ""
            Process {
                id: proc
                // Instantaneo, sem sleep: imprime contadores crus e o
                // QML calcula CPU% pelo delta entre ticks de 1s.
                command: ["python3", "-c",
                    "import os\n"
                    + "v=[int(x) for x in open('/proc/stat').readline().split()[1:9]]\n"
                    + "mi={l.split(':')[0]:int(l.split()[1]) for l in open('/proc/meminfo') if ':' in l}\n"
                    + "ram=100*(1-mi['MemAvailable']/mi['MemTotal'])\n"
                    + "up=float(open('/proc/uptime').read().split()[0])\n"
                    + "la=open('/proc/loadavg').read().split()\n"
                    + "print(f'{sum(v)} {v[3]+v[4]} {ram:.0f} {int(up//3600)}h{int(up%3600//60):02d} {os.getloadavg()[0]:.2f} {la[3]}')\n"]
                stdout: SplitParser {
                    onRead: data => {
                        const p = data.trim().split(" ")
                        if (p.length >= 5) {
                            const total = Number(p[0]); const idle = Number(p[1])
                            const dt = total - s.prevTotal
                            if (s.prevTotal >= 0 && dt > 0)
                                s.cpu = Math.max(0, Math.min(100,
                                    100 * (1 - (idle - s.prevIdle) / dt)))
                            s.prevTotal = total; s.prevIdle = idle
                            s.ram = Number(p[2])
                            s.uptime = p[3]; s.load = p[4]
                            s.procs = p.length >= 6 ? p[5] : ""
                        }
                    }
                }
            }
            // 1s so enquanto o widget existe e o desktop esta ligado;
            // sem widget o componente nem nasce, custo zero.
            Timer { interval: 1000; repeat: true; triggeredOnStart: true
                    running: root.visible && Config.desktopEnabled
                    onTriggered: if (!proc.running) proc.running = true }
            Column {
                anchors.fill: parent
                anchors.margins: Design.space16
                spacing: Design.space12
                Row {
                    width: parent.width
                    Repeater {
                        model: [
                            { label: "CPU", value: s.cpu, color: Design.accent },
                            { label: "RAM", value: s.ram, color: Theme.tertiary }
                        ]
                        delegate: Item {
                            required property var modelData
                            width: parent.width / 2
                            height: root.compact ? 78 : 118
                            // Sem Behavior: interpolar o arco repintava
                            // o Canvas (CPU) a cada frame por 220ms a
                            // cada tick de 1s, pra fingir dado que so
                            // chega 1x/s. Arco e numero andam juntos,
                            // um repaint por tick.
                            property real shown: modelData.value
                            onShownChanged: gauge.requestPaint()
                            Canvas {
                                id: gauge
                                anchors.centerIn: parent
                                width: Math.min(parent.width, parent.height)
                                height: width
                                onPaint: {
                                    const ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    const cx = width / 2, cy = height / 2
                                    const r = width / 2 - 7
                                    const start = Math.PI * 0.75
                                    const sweep = Math.PI * 1.5
                                    ctx.lineWidth = 8
                                    ctx.lineCap = "round"
                                    ctx.strokeStyle = Design.veil(0.12)
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, r, start, start + sweep)
                                    ctx.stroke()
                                    const frac = Math.max(0, Math.min(1,
                                        parent.shown / 100))
                                    ctx.strokeStyle = parent.modelData.value > 85
                                        ? Design.danger : parent.modelData.color
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, r, start,
                                            start + sweep * Math.max(0.012, frac))
                                    ctx.stroke()
                                }
                            }
                            Column {
                                anchors.centerIn: parent; spacing: 0
                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.value < 0 ? "—"
                                        : Math.round(modelData.value) + "%"
                                    font.pixelSize: Design.textHeading
                                    font.weight: Font.DemiBold
                                }
                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.label
                                    color: Design.muted
                                    font.pixelSize: Design.textCaption
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.6
                                }
                            }
                        }
                    }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Design.space8
                    visible: !root.compact
                    Repeater {
                        model: [
                            { glyph: "\uf017",
                              text: I18n.tr("Ligado há") + " " + s.uptime },
                            { glyph: "\uf0e4",
                              text: I18n.tr("Carga") + " " + s.load },
                            // Bloco largo (tela inicial) mostra os
                            // processos rodando/total, estilo htop.
                            { glyph: "\uf0c9",
                              text: I18n.tr("Processos") + " " + s.procs,
                              wideOnly: true }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: sysChip.width + Design.space12 * 2
                            height: 26; radius: Design.radiusPill
                            color: Design.surface2
                            visible: !modelData.wideOnly || root.width > 420
                            Row {
                                id: sysChip
                                anchors.centerIn: parent; spacing: Design.space4
                                Icon { glyph: modelData.glyph
                                       color: Design.accent; font.pixelSize: 11
                                       anchors.verticalCenter: parent.verticalCenter }
                                Label { text: modelData.text
                                        color: Design.muted
                                        font.pixelSize: Design.textSmall
                                        anchors.verticalCenter: parent.verticalCenter }
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= Calendario — dia gigante + grade do mes
    Component {
        id: calendarComp
        Item {
            id: cal
            readonly property date today: new Date()
            readonly property int year: today.getFullYear()
            readonly property int month: today.getMonth()
            readonly property int firstDow:
                (new Date(year, month, 1).getDay() + 6) % 7
            readonly property int days: new Date(year, month + 1, 0).getDate()
            Row {
                anchors.fill: parent
                anchors.margins: Design.space16
                spacing: Design.space12
                Column {
                    width: 76
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0
                    Label {
                        text: I18n.locale.dayName(cal.today.getDay(),
                                Locale.ShortFormat).replace(".", "")
                                .toUpperCase()
                        color: Design.accent
                        font.pixelSize: Design.textCaption
                        font.weight: Font.Bold; font.letterSpacing: 1.4
                        width: parent.width; elide: Text.ElideRight
                    }
                    Label {
                        text: cal.today.getDate()
                        font.pixelSize: 58 * Config.fontScale
                        font.weight: Font.Light
                    }
                    Label {
                        text: I18n.dateString(cal.today, "MMMM")
                        color: Design.muted; font.pixelSize: Design.textSmall
                        font.capitalization: Font.Capitalize
                        width: parent.width; elide: Text.ElideRight
                    }
                }
                Rectangle {
                    width: 1; height: parent.height - Design.space16
                    anchors.verticalCenter: parent.verticalCenter
                    color: Design.hairline
                }
                Column {
                    width: parent.width - 76 - Design.space12 * 2 - 1
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Grid {
                        columns: 7; width: parent.width
                        Repeater {
                            model: 7
                            delegate: Label {
                                required property int index
                                width: parent.width / 7
                                horizontalAlignment: Text.AlignHCenter
                                text: I18n.locale.dayName((index + 1) % 7,
                                        Locale.NarrowFormat).toUpperCase()
                                color: index >= 5 ? Design.faint : Design.muted
                                font.pixelSize: Design.textCaption
                                font.weight: Font.Bold
                            }
                        }
                    }
                    Grid {
                        columns: 7; width: parent.width
                        Repeater {
                            model: 42
                            delegate: Item {
                                required property int index
                                readonly property int day:
                                    index - cal.firstDow + 1
                                readonly property bool valid:
                                    day >= 1 && day <= cal.days
                                readonly property bool isToday:
                                    valid && day === cal.today.getDate()
                                width: parent.width / 7
                                height: Math.max(17,
                                    (cal.height - Design.space16 * 2 - 22) / 6)
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 23; height: 23; radius: 11.5
                                    color: isToday ? Design.accent
                                                   : "transparent"
                                }
                                Label {
                                    anchors.centerIn: parent
                                    text: valid ? day : ""
                                    font.pixelSize: Design.textSmall
                                    color: isToday ? Design.onAccent
                                         : index % 7 >= 5 ? Design.faint
                                         : Design.muted
                                    font.weight: isToday ? Font.Bold
                                                         : Font.Normal
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= Notas — folha pautada com alfinete
    Component {
        id: notesComp
        Item {
            id: nt
            // Linhas da pauta
            Repeater {
                model: Math.ceil(nt.height / 17)
                delegate: Rectangle {
                    required property int index
                    x: 0; y: 50 + index * 17
                    width: nt.width; height: 1
                    color: Design.hairline
                }
            }
            // Margem da folha
            Rectangle {
                x: 36; y: 0; width: 1; height: parent.height
                color: Qt.rgba(Theme.primary.r, Theme.primary.g,
                               Theme.primary.b, 0.35)
            }
            // Alfinete
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 10; width: 13; height: 13; radius: 6.5
                color: Design.accent
                Rectangle {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -2
                    anchors.verticalCenterOffset: -2
                    width: 4; height: 4; radius: 2
                    color: Design.veil(0.75)
                }
            }
            TextEdit {
                id: edit
                anchors.fill: parent
                anchors.leftMargin: 46
                anchors.rightMargin: Design.space12
                anchors.topMargin: 34
                anchors.bottomMargin: 24
                text: root.noteText
                color: Design.ink
                font.family: Config.fontFamily
                font.pixelSize: Design.textBody + 1
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                onEditingFinished: root.noteEdited(text)
                onActiveFocusChanged: if (!activeFocus) root.noteEdited(text)
            }
            Label {
                anchors.fill: edit
                visible: opacity > 0.01
                opacity: edit.text.length === 0 && !edit.activeFocus ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                text: I18n.tr("Escreva uma nota…")
                color: Design.faint
                font.pixelSize: Design.textBody + 1
                font.italic: true
            }
            Row {
                anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.rightMargin: Design.space12
                anchors.bottomMargin: Design.space8
                spacing: Design.space4
                Icon { glyph: "\uf040"; color: Design.faint; font.pixelSize: 10
                       anchors.verticalCenter: parent.verticalCenter }
                Label {
                    text: edit.text.length
                    color: Design.faint; font.pixelSize: Design.textCaption
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // ================= Analisador mini — montanha MiniMeters com reflexo
    Component {
        id: analyzerComp
        Item {
            id: a
            property var bars: []
            property var peaks: []
            property int frame: 0
            function colorFor(v) {
                // Cor por volume, como o analisador principal (MiniMeters)
                if (v < 0.25) return "#00e68a"
                if (v < 0.45) return "#00d5ff"
                if (v < 0.62) return "#1e3cff"
                if (v < 0.78) return "#6a00ff"
                if (v < 0.9) return "#ff00c8"
                return "#ff5a00"
            }
            // Espectro compartilhado (services/Spectrum): um cava so
            // pra shell inteira, refcount -- sem processo duplicado
            // nem running permanente.
            property bool spectrumHeld: false
            function syncSpectrum() {
                const want = a.visible && Config.desktopEnabled
                if (want && !spectrumHeld) { Spectrum.acquire(); spectrumHeld = true }
                else if (!want && spectrumHeld) { Spectrum.release(); spectrumHeld = false }
            }
            onVisibleChanged: syncSpectrum()
            Component.onCompleted: syncSpectrum()
            Component.onDestruction: if (spectrumHeld) Spectrum.release()
            Connections { target: Config
                function onDesktopEnabledChanged() { a.syncSpectrum() } }
            Connections { target: Spectrum
                function onFrame(parts) {
                    if (!a.spectrumHeld || parts.length < 16) return
                    const out = []
                    const pk = a.peaks.slice()
                    for (let i = 0; i < 32; i++) {
                        const lo = Math.floor(i * parts.length / 32)
                        const hi = Math.max(lo + 1, Math.ceil((i + 1) * parts.length / 32))
                        let mv = 0
                        for (let j = lo; j < hi && j < parts.length; j++)
                            mv = Math.max(mv, parts[j] || 0)
                        const v = Math.min(1, Math.max(0, mv / 100))
                        out.push(v)
                        pk[i] = Math.max(v, (pk[i] || 0) - 0.008)
                    }
                    a.bars = out
                    a.peaks = pk
                    if (++a.frame % 2 === 0) canvas.requestPaint()
                } }
            Label {
                anchors.left: parent.left; anchors.top: parent.top
                anchors.leftMargin: Design.space12
                anchors.topMargin: Design.space8
                text: I18n.tr("Analisador").toUpperCase()
                color: Design.muted
                font.pixelSize: Design.textCaption
                font.weight: Font.Bold; font.letterSpacing: 2
            }
            Canvas {
                id: canvas
                anchors.fill: parent
                anchors.topMargin: 26
                anchors.bottomMargin: 18
                anchors.leftMargin: Design.space12
                anchors.rightMargin: Design.space12
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const n = a.bars.length
                    if (n === 0) return
                    const base = height * 0.8
                    // linhas de grade pontilhadas
                    ctx.fillStyle = Design.veil(0.10)
                    for (let g = 1; g <= 3; g++)
                        for (let x = 0; x < width; x += 7)
                            ctx.fillRect(x, base * g / 4, 2, 1)
                    const bw = width / n
                    for (let i = 0; i < n; i++) {
                        const v = Math.max(0.03, a.bars[i])
                        const h = v * base
                        ctx.fillStyle = a.colorFor(v)
                        ctx.fillRect(i * bw + 1, base - h, bw - 2, h)
                        // reflexo abaixo da base
                        ctx.globalAlpha = 0.16
                        ctx.fillRect(i * bw + 1, base + 2, bw - 2,
                                     Math.min(h * 0.4, height - base - 2))
                        ctx.globalAlpha = 1
                        // peak hold
                        const pv = a.peaks[i] || 0
                        if (pv > 0.04) {
                            ctx.fillStyle = Design.veil(0.85)
                            ctx.fillRect(i * bw + 1, base - pv * base - 2,
                                         bw - 2, 2)
                        }
                    }
                    ctx.fillStyle = Design.veil(0.22)
                    ctx.fillRect(0, base, width, 1)
                }
            }
            Label {
                anchors.left: parent.left; anchors.bottom: parent.bottom
                anchors.leftMargin: Design.space12
                anchors.bottomMargin: 3
                text: "20 Hz"; color: Design.faint
                font.pixelSize: Design.textCaption
            }
            Label {
                anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.rightMargin: Design.space12
                anchors.bottomMargin: 3
                text: "20 kHz"; color: Design.faint
                font.pixelSize: Design.textCaption
            }
        }
    }

    // ================= Moon — orbita de iterador
    Component {
        id: moonComp
        Item {
            id: mn
            // Aneis concentricos de fundo
            Repeater {
                model: [150, 210, 270]
                delegate: Rectangle {
                    required property int modelData
                    x: 62 - modelData / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: modelData; height: modelData
                    radius: modelData / 2; color: "transparent"
                    border.width: 1; border.color: Design.hairline
                    opacity: 0.7
                }
            }
            Row {
                anchors.fill: parent
                anchors.margins: Design.space12
                spacing: Design.space16
                Item {
                    width: 88; height: 88
                    anchors.verticalCenter: parent.verticalCenter
                    // Orbita com satelite
                    Item {
                        anchors.fill: parent
                        // paused, nao running: minimalista/desligada
                        // ou desktop desligado congela a orbita no
                        // angulo atual, sem loop invisivel e sem
                        // salto pra 0 ao voltar.
                        RotationAnimation on rotation {
                            from: 0; to: 360; duration: 26000
                            loops: Animation.Infinite
                            running: true
                            paused: !(Motion.continuous
                                      && Config.desktopEnabled)
                        }
                        Rectangle {
                            anchors.fill: parent; radius: width / 2
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(Theme.primary.r,
                                Theme.primary.g, Theme.primary.b, 0.4)
                        }
                        Rectangle {
                            x: parent.width / 2 - 4; y: -4
                            width: 8; height: 8; radius: 4
                            color: Design.accent
                        }
                    }
                    Image {
                        anchors.centerIn: parent
                        width: 72; height: 72
                        fillMode: Image.PreserveAspectCrop
                        source: "file://" + Quickshell.env("HOME") + "/.face.jpg"
                        asynchronous: true
                        sourceSize.width: 144
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true; maskSource: moonMask }
                        Item {
                            id: moonMask
                            width: 72; height: 72
                            layer.enabled: true; visible: false
                            Rectangle { anchors.fill: parent
                                        radius: 36; color: "white" }
                        }
                    }
                }
                Column {
                    width: parent.width - 88 - Design.space16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Design.space4
                    Row {
                        spacing: Design.space8
                        Label {
                            text: "Moon"
                            font.pixelSize: Design.textHeading
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: "#00e68a"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Label {
                            text: I18n.tr("sua assistente na Sirius")
                            color: Design.faint
                            font.pixelSize: Design.textCaption
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    Label {
                        text: I18n.tr("Você não é o primeiro a passar por aqui.")
                        color: Design.muted
                        font.pixelSize: Design.textSmall
                        font.italic: true
                        width: parent.width; wrapMode: Text.Wrap
                        maximumLineCount: 2; elide: Text.ElideRight
                    }
                    Item { width: 1; height: 2 }
                    Rectangle {
                        width: talkLabel.width + Design.space20
                        height: 30; radius: Design.radiusPill
                        color: talkArea.containsMouse
                            ? Design.activeBgStrong : Design.accent
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: talkArea.pressed ? Motion.pressScale : talkArea.containsMouse ? Motion.cardHoverScale : 1
                        Behavior on scale { NumberAnimation { duration: talkArea.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                        Label {
                            id: talkLabel; anchors.centerIn: parent
                            text: I18n.tr("Conversar")
                            color: talkArea.containsMouse
                                ? Design.accent : Design.onAccent
                            font.pixelSize: Design.textSmall
                            font.weight: Font.Bold
                        }
                        MouseArea {
                            id: talkArea; anchors.fill: parent
                            hoverEnabled: true
                            onClicked: Quickshell.execDetached(
                                ["qs", "-c", "sirius-shell", "ipc", "call",
                                 "sirius", "moon"])
                        }
                    }
                }
            }
        }
    }

    // ================= Fetch — resumo real do sistema (scripts/fetch.py)
    Component {
        id: fetchComp
        Item {
            id: f
            property var info: null
            property bool failed: false
            function rows() {
                const i = f.info || {}
                const dash = "—"
                const all = [
                    { label: I18n.tr("Sistema"), value: i.os || dash },
                    { label: I18n.tr("Kernel"), value: i.kernel || dash },
                    { label: I18n.tr("Tempo ligado"), value: i.uptime || dash },
                    { label: I18n.tr("Pacotes"),
                      value: i.packages >= 0
                          ? i.packages + (i.packageManager
                              ? " (" + i.packageManager + ")" : "")
                          : dash },
                    { label: I18n.tr("Shell"), value: i.shell || dash },
                    { label: "WM", value: i.wm || dash },
                    { label: I18n.tr("Terminal"), value: i.terminal || dash }
                ]
                // Bloco de uma fileira nao comporta as sete linhas:
                // mostra o essencial em vez de cortar no meio.
                return root.compact ? all.slice(0, 3) : all
            }
            Process {
                id: fetchProc
                command: ["python3", Quickshell.shellDir + "/scripts/fetch.py",
                          "--shell", Config.sysTermShell,
                          "--terminal", Config.sysTermEmulator]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try { f.info = JSON.parse(text); f.failed = false }
                        catch (e) { f.failed = true }
                    }
                }
                onExited: (code, status) => { if (code !== 0) f.failed = true }
            }
            // Gated de verdade: sem widget o componente nem nasce;
            // desktop desligado = nenhum processo. 60s basta pra
            // uptime/pacotes (resolucao de minuto, sem polling).
            Timer { interval: 60000; repeat: true; triggeredOnStart: true
                    running: root.visible && Config.desktopEnabled
                    onTriggered: if (!fetchProc.running) fetchProc.running = true }
            Connections { target: Config
                function onSysTermShellChanged() {
                    if (root.visible && Config.desktopEnabled
                            && !fetchProc.running) fetchProc.running = true }
                function onSysTermEmulatorChanged() {
                    if (root.visible && Config.desktopEnabled
                            && !fetchProc.running) fetchProc.running = true } }
            Row {
                anchors.fill: parent
                anchors.margins: Design.space16
                spacing: Design.space20
                Image {
                    visible: root.width >= 480 && !root.compact
                    width: visible ? Math.min(118, parent.height - 48) : 0
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    source: Config.logoSource(Config.logoDistro)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    sourceSize.width: 236
                    opacity: 0.92
                }
                Column {
                    width: parent.width - (root.width >= 480 && !root.compact
                        ? Math.min(118, parent.height - 48) + Design.space20 : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Label {
                        width: parent.width; elide: Text.ElideRight
                        text: f.info && f.info.user
                            ? f.info.user + "@" + (f.info.host || "")
                            : f.failed ? I18n.tr("Sem dados")
                                       : I18n.tr("Carregando…")
                        color: Design.accent
                        font.family: Config.sysMonoFont
                        font.pixelSize: Design.textBody
                        font.weight: Font.Bold
                    }
                    Rectangle {
                        width: Math.min(parent.width, 190); height: 2
                        radius: 1; color: Design.accent; opacity: 0.55
                    }
                    Repeater {
                        model: f.rows()
                        delegate: Row {
                            required property var modelData
                            width: parent.width
                            spacing: Design.space8
                            Label {
                                width: root.width >= 480 ? 118 : 92
                                text: modelData.label
                                color: Design.muted
                                font.family: Config.sysMonoFont
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Label {
                                width: parent.width
                                    - (root.width >= 480 ? 118 : 92)
                                    - Design.space8
                                text: modelData.value
                                font.family: Config.sysMonoFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= Cmatrix/pipes/htop — janelas de terminal
    // Prompt mono no canto: sao brinquedos de terminal rodando no
    // desktop, o rotulo diz qual comando e (vibe do dashboard
    // Terminal sem esconder o que cada widget e).
    Component {
        id: cmatrixComp
        Item {
            CmatrixWidget { anchors.fill: parent }
            Rectangle {
                x: Design.space8; y: Design.space8
                width: promptC.width + Design.space8 * 2; height: 22
                radius: 6; color: Qt.rgba(0, 0, 0, 0.55)
                Label { id: promptC; anchors.centerIn: parent
                        text: "$ cmatrix"; color: Design.accent
                        font.family: Config.sysMonoFont
                        font.pixelSize: 12; font.weight: Font.Bold }
            }
        }
    }
    Component {
        id: pipesComp
        Item {
            PipesWidget { anchors.fill: parent }
            Rectangle {
                x: Design.space8; y: Design.space8
                width: promptP.width + Design.space8 * 2; height: 22
                radius: 6; color: Qt.rgba(0, 0, 0, 0.55)
                Label { id: promptP; anchors.centerIn: parent
                        text: "$ pipes.sh"; color: Design.accent
                        font.family: Config.sysMonoFont
                        font.pixelSize: 12; font.weight: Font.Bold }
            }
        }
    }
    Component {
        id: htopComp
        HtopWidget { anchors.fill: parent }
    }
}
