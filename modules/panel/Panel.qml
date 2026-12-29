import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../settings"
// Rede de menus estilo Noctalia: painel principal com sidebar de icones,
// conteudo trocando por aba. Transparente com blur, sem bordas coloridas,
// Geist, cantos arredondados, animacoes Motion. Tudo interativo de verdade.
// Acabamento: cards agrupados, linhas densas, hierarquia tipografica,
// estados hover/press/ativo consistentes em todas as abas.
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    onOpenChanged: {
        if (open) enteredOnce = true
        else { root.tele = null; root.cpuHist = []; root.ramHist = [] }
    }
    property string tab: "home"
    property int tabDir: 1
    property string prevTab: "home"
    property var notifHistory: []
    signal clearNotifications()
    signal welcomeRequested()
    visible: open || panel.opacity > 0.01
    anchors.top: true; anchors.left: true
    margins.top: 64; margins.left: 470
    implicitWidth: 980; implicitHeight: 800
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:panel" : "siriusnoblur:" + "sirius:panel".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    OutsideCatcher { active: root.open; onClicked: root.open = false }
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open && !settingsContent.capturing
        onActivated: { if (navSearch.text !== "") navSearch.text = ""; else root.open = false } }

    // ---- tokens visuais (sem bordas coloridas; superficies neutras) ----
    readonly property color ink: Design.ink
    readonly property color muted: Design.muted
    readonly property color faint: Design.faint
    readonly property color cardBg: Design.surface1
    readonly property color cardHover: Design.surface2
    readonly property color insetBg: Design.inset
    readonly property color activeBg: Design.activeBg
    readonly property color activeBgStrong: Design.activeBgStrong

    readonly property var tabs: [
        { id: "home", glyph: "\uf015", title: I18n.tr("Início"), sub: I18n.tr("Acesso rápido"), keys: "inicio acesso rapido toggles wifi bluetooth cafeina" },
        { id: "media", glyph: "\uf001", title: I18n.tr("Mídia"), sub: I18n.tr("Reproduzindo agora"), keys: "midia musica tocando spotify player reproduzindo" },
        { id: "audio", glyph: "\uf028", title: I18n.tr("Áudio"), sub: I18n.tr("Saída, entrada e apps"), keys: "audio som volume saida entrada microfone apps fone" },
        { id: "display", glyph: "\uf108", title: I18n.tr("Tela"), sub: I18n.tr("Brilho e modo noturno"), keys: "tela brilho modo noturno monitor" },
        { id: "system", glyph: "\uf21e", title: I18n.tr("Sistema"), sub: I18n.tr("Uso de recursos"), keys: "sistema cpu ram gpu memoria telemetria recursos processos" },
        { id: "network", glyph: "\uf1eb", title: I18n.tr("Rede"), sub: I18n.tr("Wi-Fi e conexões"), keys: "rede wifi wi-fi conexoes internet" },
        { id: "bluetooth", glyph: "\uf294", title: "Bluetooth", sub: I18n.tr("Dispositivos pareados"), keys: "bluetooth dispositivos pareados fone" },
        { id: "weather", glyph: "\uf0c2", title: I18n.tr("Clima"),
          sub: Config.weatherCity !== "" ? Config.weatherCity : I18n.tr("Escolha uma cidade"), keys: "clima tempo previsao cidade temperatura" },
        { id: "calendar", glyph: "\uf073", title: I18n.tr("Calendário"), sub: I18n.tr("Mês atual"), keys: "calendario mes data agenda" },
        { id: "notifications", glyph: "\uf0f3", title: I18n.tr("Notificações"), sub: I18n.tr("Histórico e não perturbe"), keys: "notificacoes historico nao perturbe dnd" },
        { id: "clipboard", glyph: "\uf0ea", title: "Clipboard", sub: I18n.tr("Histórico de cópias"), keys: "clipboard area transferencia copias historico" },
        { id: "battery", glyph: "\uf240", title: I18n.tr("Bateria"), sub: I18n.tr("Dispositivos e carga"), keys: "bateria carga dispositivos controle" },
        { id: "privacy", glyph: "\uf06e", title: I18n.tr("Privacidade"), sub: I18n.tr("Microfone e alertas"), keys: "privacidade microfone camera alertas" },
    ]

    // Busca unificada: um campo so pros dois grupos. Antes a caixa
    // alimentava so settingsContent.query e filtrava Configuracoes;
    // buscar "rede" nao achava a aba Rede do Menu.
    property string searchQuery: ""
    function normSearch(x) {
        return (x || "").toLowerCase()
            .normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    }
    readonly property var searchResults: {
        const q = normSearch(searchQuery.trim())
        if (q === "") return []
        const menuLabel = normSearch("Menu")
        const cfgLabel = normSearch(I18n.tr("CONFIGURAÇÕES"))
        const out = []
        const score = (title, sub, keys, group) => {
            const t = normSearch(title)
            if (t === q) return 0
            if (t.startsWith(q)) return 1
            if (t.includes(q)) return 2
            if (normSearch(sub).includes(q)) return 3
            if ((keys || "").includes(q)) return 4
            if (group.includes(q)) return 5
            return -1
        }
        for (const t of tabs) {
            const sc = score(t.title, t.sub, t.keys, menuLabel)
            if (sc >= 0) out.push({ id: t.id, glyph: t.glyph, title: t.title,
                group: "Menu", score: sc, order: out.length })
        }
        for (const sec of settingsContent.sections) {
            const sc = score(sec.title, "", sec.keys, cfgLabel)
            if (sc >= 0) out.push({ id: "cfg:" + sec.id, glyph: sec.glyph,
                title: sec.title, group: I18n.tr("Configurações"),
                score: sc, order: out.length })
        }
        out.sort((a, b) => a.score - b.score || a.order - b.order)
        return out
    }
    function goSearchResult(r) {
        if (!r) return
        root.tab = r.id
        navSearch.text = ""
    }
    readonly property bool isCfg: tab.startsWith("cfg:")
    function titleFor(id) {
        if (id.startsWith("cfg:")) {
            for (const sec of settingsContent.sections)
                if (sec.id === id.slice(4)) return sec.title
            return I18n.tr("Configurações")
        }
        for (const t of tabs) if (t.id === id) return t.title; return id }
    function subFor(id) {
        if (id.startsWith("cfg:")) return I18n.tr("Configurações da Sirius")
        for (const t of tabs) if (t.id === id) return t.sub; return "" }
    function normalize(name) {
        if (name.startsWith("cfg:")) {
            for (const sec of settingsContent.sections)
                if (sec.id === name.slice(4)) return name
        }
        const map = { "clock": "calendar", "controlcenter": "home", "controlcenter-media": "media",
                      "settings": "cfg:tema", "settings-tab": "cfg:tema",
                      "inicio": "home", "midia": "media", "audio": "audio",
                      "tela": "display", "sistema": "system", "rede": "network",
                      "clima": "weather", "calendario": "calendar",
                      "notificacoes": "notifications", "notifications-tab": "notifications",
                      "bateria": "battery",
                      "privacidade": "privacy" }
        if (map[name]) return map[name]
        if (tabs.some(t => t.id === name)) return name
        for (const sec of settingsContent.sections)
            if (sec.id === name) return "cfg:" + name
        return "home"
    }
    function show(name) {
        tab = normalize(name)
        open = true; refresh(); contentFade.restart()
        if (isCfg) settingsContent.refreshInfo()
    }
    function toggle(name) {
        const target = normalize(name)
        if (open && tab === target) { open = false; return }
        show(target)
    }
    function close() { open = false }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var player: Mpris.players.values.length > 0 ? Mpris.players.values[0] : null
    // Sem tracker, audio.volume/muted (sink, source e streams) nao atualizam
    PwObjectTracker { objects: {
        const o = []
        if (root.sink) o.push(root.sink)
        if (root.source) o.push(root.source)
        for (const n of Pipewire.nodes.values) if (n.isStream && n.audio) o.push(n)
        return o } }
    property string wifiState: "?"
    property var wifiData: []
    property bool wifiScanning: false
    property bool wifiScanDenied: false
    property double wifiLastScan: 0
    // Busca de verdade ao abrir a aba, com debounce: reabrir em
    // menos de 15s reaproveita a lista; o botao forca.
    function wifiScan(force) {
        if (wifiProc.running) return
        const now = Date.now()
        if (!force && wifiLastScan > 0 && now - wifiLastScan < 15000) return
        wifiLastScan = now
        wifiScanning = true
        wifiScanDenied = false
        wifiProc.running = true
    }
    property string wifiPendingSsid: ""
    property string wifiError: ""
    property bool wifiConnecting: false
    property string btState: "?"; property string btList: ""
    property string batData: ""; property string clipData: ""
    // Telemetria ao vivo (scripts/telemetry.py stream, 1 linha JSON/s,
    // so com a aba Sistema aberta). Historico de 60s p/ os graficos.
    property var tele: null
    property var cpuHist: []
    property var ramHist: []
    property string weatherData: ""; property int brightness: -2; property bool night: false
    property int calOffset: 0
    function refresh() {
        wifiStateProc.running = true; btStateProc.running = true; briProc.running = true; nightProc.running = true
        if (tab === "network") wifiScan(false)
        if (tab === "bluetooth") btProc.running = true

        if (tab === "battery") batProc.running = true
        if (tab === "clipboard") clipProc.running = true
        if (tab === "weather" && Config.weatherCity.trim() !== ""
                && (weatherData === "" || weatherData === "erro"))
            weatherProc.running = true
    }
    onTabChanged: {
        const ids = tabs.map(t => t.id)
        for (const sec of settingsContent.sections) ids.push("cfg:" + sec.id)
        tabDir = ids.indexOf(tab) >= ids.indexOf(prevTab) ? 1 : -1
        prevTab = tab
        if (open) { refresh(); contentFade.restart() }
    }
    Process { id: wifiStateProc; command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector { onStreamFinished: root.wifiState = text.trim() } }
    // Coletor de busca: pede rescan, espera o resultado e emite
    // JSON por etapa. Antes o rescan tinha o erro engolido e a
    // lista saia 1s depois, do cache velho que so guarda a
    // conectada -- por isso so aparecia a rede dele.
    Process { id: wifiProc
        command: ["python3", Quickshell.shellDir + "/scripts/wifi-scan.py"]
        stdout: SplitParser { onRead: line => {
            try {
                const d = JSON.parse(line)
                root.wifiData = d.networks || []
                root.wifiScanning = d.state === "scanning"
                root.wifiScanDenied = d.state === "denied"
            } catch (e) {}
        } }
        onExited: root.wifiScanning = false }
    Process { id: btStateProc; command: ["sh", "-c", "bluetoothctl show | awk '/Powered/{print $2}'"]
        stdout: StdioCollector { onStreamFinished: root.btState = text.trim() } }
    Process { id: btProc
        command: ["sh", "-c", "bluetoothctl devices Paired; echo ---; bluetoothctl devices Connected; echo ---; bluetoothctl devices"]
        stdout: StdioCollector { onStreamFinished: root.btList = text.trim() } }
    Process { id: teleProc
        // Nasce ao abrir a aba Sistema, morre ao sair/fechar: nada
        // coletando atras, maquina e um PS4.
        running: root.open && root.tab === "system"
        command: ["python3", Quickshell.shellDir + "/scripts/telemetry.py", "stream"]
        stdout: SplitParser { onRead: data => {
            try {
                const d = JSON.parse(data)
                root.tele = d
                if (d.cpu !== null && d.cpu !== undefined) {
                    const h = root.cpuHist.slice(-59); h.push(d.cpu)
                    root.cpuHist = h
                }
                if (d.mem) {
                    const h = root.ramHist.slice(-59); h.push(d.mem.pct)
                    root.ramHist = h
                }
            } catch (e) {}
        } } }
    Process { id: batProc
        command: ["sh", "-c", "upower -d 2>/dev/null | awk '/^Device:/{if(dev!=\"\"&&pct!=\"\")print dev\"|\"model\"|\"pct\"|\"state; dev=$2;model=\"\";pct=\"\";state=\"\"} /model:/{sub(/.*model:[ ]*/,\"\");model=$0} /percentage:/{pct=$2} /state:/{state=$2} END{if(dev!=\"\"&&pct!=\"\")print dev\"|\"model\"|\"pct\"|\"state}'"]
        stdout: StdioCollector { onStreamFinished: root.batData = text.trim() } }
    Process { id: clipProc
        command: ["sh", "-c", "pgrep -f 'wl-paste.*cliphist' >/dev/null || (wl-paste --type text --watch cliphist store >/dev/null 2>&1 &); cliphist list 2>/dev/null | head -16"]
        stdout: StdioCollector { onStreamFinished: root.clipData = text.trim() } }
    // -c backlight: sem isso o brightnessctl le/mexe nos LEDs do PS4 (TV sem DDC)
    Process { id: briProc; command: ["sh", "-c", "brightnessctl -c backlight -m 2>/dev/null | cut -d, -f4 | tr -d %"]
        stdout: StdioCollector { onStreamFinished: { const v = parseInt(text.trim())
            root.brightness = isNaN(v) ? -1 : v } } }
    Process { id: nightProc; command: ["sh", "-c", "pgrep -x hyprsunset"]
        stdout: StdioCollector { onStreamFinished: root.night = text.trim() !== "" } }
    readonly property string weatherLang: Config.language === "pt-BR" ? "pt" : Config.language
    Process { id: weatherProc
        // Sem cidade escolhida nao busca nada: wttr.in/ sem cidade
        // geolocaliza por IP, e a Sirius nao finge que escolheu por voce.
        command: Config.weatherCity.trim() === "" ? ["true"]
            : ["curl", "-s", "--max-time", "6",
                "wttr.in/" + encodeURIComponent(Config.weatherCity.trim())
                + "?format=%C|%t|%h|%w&lang=" + root.weatherLang]
        // curl falhou (sem rede/timeout): sentinela "erro" em vez de
        // "" eterno -- senao a aba fica em "Carregando..." pra sempre
        // e nunca tenta de novo.
        stdout: StdioCollector { onStreamFinished: {
            const t = text.trim()
            root.weatherData = t.indexOf("|") >= 0 ? t : "erro"
        } } }
    // Wi-Fi: conectar com senha quando a rede e protegida e nova.
    // A senha vai pelo stdin do nmcli --ask, nunca como argumento
    // (argumento aparece no ps pra qualquer usuario) e nunca e
    // salva pela shell -- quem guarda e o NetworkManager.
    // Sucesso e o codigo de saida, nao texto localizado do nmcli.
    Process { id: wifiConnectProc
        property string ssid: ""
        property string password: ""
        command: password !== ""
            ? ["nmcli", "--ask", "device", "wifi", "connect", ssid]
            : ["nmcli", "device", "wifi", "connect", ssid]
        stdinEnabled: true
        onStarted: { if (password !== "") write(password + "\n")
            stdinEnabled = false }
        stdout: StdioCollector { id: wifiOut }
        onExited: (code, status) => {
            stdinEnabled = true
            root.wifiConnecting = false
            if (code === 0) {
                root.wifiPendingSsid = ""; root.wifiError = ""
                wifiPasswordInput.text = ""
            } else {
                root.wifiError = I18n.tr("Não consegui conectar. Confere a senha e tenta de novo.")
            }
            wifiConnectProc.password = ""
            root.refresh()
        } }
    function wifiTap(net) {
        if (net.connected || root.wifiConnecting || net.ssid === "") return
        root.wifiError = ""
        wifiPasswordInput.text = ""
        if (net.security !== "") {
            // Tenta primeiro sem senha (rede ja conhecida); se
            // falhar, o campo de senha aparece pra esta rede.
            root.wifiPendingSsid = net.ssid
        }
        root.wifiConnecting = true
        wifiConnectProc.ssid = net.ssid
        wifiConnectProc.password = ""
        wifiConnectProc.running = true
    }
    function wifiConnectWithPassword(password) {
        if (root.wifiPendingSsid === "" || password === "") return
        // Campo limpo ja no envio: senha de uma rede nao fica
        // esperando a proxima (nem em erro, nem em sucesso).
        wifiPasswordInput.text = ""
        root.wifiConnecting = true
        root.wifiError = ""
        wifiConnectProc.ssid = root.wifiPendingSsid
        wifiConnectProc.password = password
        wifiConnectProc.running = true
    }
    Timer { id: refreshTimer; interval: 900; onTriggered: root.refresh() }
    Timer { id: scanTimer; interval: 8500; onTriggered: btProc.running = true }
    Timer { interval: 1000; running: root.open && root.tab === "media"; repeat: true
        onTriggered: if (root.player) root.player.positionChanged() }

    // ================= componentes =================
    component SectionLabel: Label {
        font.pixelSize: 11; font.weight: Font.DemiBold; color: root.muted
        font.letterSpacing: 1.2; Layout.fillWidth: true; Layout.topMargin: 2
    }
    component Card: Rectangle {
        default property alias items: cardCol.data
        property int pad: 16
        Layout.fillWidth: true; radius: Design.radiusLg; color: root.cardBg
        implicitHeight: cardCol.implicitHeight + pad * 2
        ColumnLayout { id: cardCol
            anchors.fill: parent; anchors.margins: parent.pad; spacing: 12 }
    }
    component ListCard: Rectangle {
        default property alias items: listCol.data
        Layout.fillWidth: true; radius: Design.radiusLg; color: root.cardBg
        implicitHeight: listCol.implicitHeight + 12
        ColumnLayout { id: listCol
            anchors.fill: parent; anchors.margins: 6; spacing: 2 }
    }
    component Divider: Rectangle {
        Layout.fillWidth: true; height: 1; color: Design.hairline
    }
    component IconBadge: Rectangle {
        property string glyph: ""; property bool active: false; property int size: 38
        width: size; height: size; radius: size * 0.34
        color: active ? Theme.primary : Design.surface2
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        Icon { anchors.centerIn: parent; glyph: parent.glyph; font.pixelSize: 15
            color: parent.active ? Theme.onPrimaryColor : root.ink }
    }
    component SwitchPill: Rectangle {
        property bool on: false
        width: 46; height: 26; radius: 13
        color: on ? Theme.primary : Design.trackBg
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        Rectangle { width: 20; height: 20; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            x: 3
            transform: Translate { x: parent.parent.on ? 20 : 0
                Behavior on x { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
            color: parent.on ? Theme.onPrimaryColor : Design.ink
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
    }
    component SignalBars: Row {
        id: signalRoot
        property int signal: 0
        spacing: 2.5
        Repeater { model: 4
            Rectangle { required property int index
                width: 3.5; radius: 1.75
                height: 4 + index * 3
                y: 13 - height
                color: signalRoot.signal > index * 25 ? Theme.primary : Design.veil(0.18)
                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } } }
    }
    // Linha de lista densa: icone, titulo, subtitulo, trailing (check/chevron/sinal)
    component RowBtn: Rectangle {
        property string glyph: ""; property string text: ""; property string subtitle: ""
        property string trailing: ""; property string trailingGlyph: ""
        property bool active: false; property bool chevron: false; property bool check: false
        property int signal: -1; property bool badgeActive: false
        signal tapped()
        Layout.fillWidth: true; height: subtitle !== "" ? 56 : Design.rowH; radius: Design.radiusMd
        color: active ? root.activeBg : hover.hovered ? root.cardHover : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.rowPressScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        RowLayout { anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 14; spacing: 12
            IconBadge { glyph: parent.parent.glyph; visible: parent.parent.glyph !== ""
                active: parent.parent.badgeActive || parent.parent.active }
            ColumnLayout { Layout.fillWidth: true; spacing: 1
                Label { text: parent.parent.parent.text; font.pixelSize: 13
                    font.weight: Font.Medium; color: root.ink
                    elide: Text.ElideRight; Layout.fillWidth: true }
                Label { text: parent.parent.parent.subtitle; visible: text !== ""
                    font.pixelSize: 11; color: root.muted
                    elide: Text.ElideRight; Layout.fillWidth: true } }
            Label { text: parent.parent.trailing; visible: text !== ""
                font.pixelSize: 12; color: root.muted }
            SignalBars { signal: parent.parent.signal; visible: parent.parent.signal >= 0
                Layout.alignment: Qt.AlignVCenter }
            Icon { glyph: "\uf00c"; visible: parent.parent.check
                color: Theme.primary; font.pixelSize: 13 }
            Icon { glyph: parent.parent.trailingGlyph; visible: parent.parent.trailingGlyph !== ""
                color: root.faint; font.pixelSize: 12 }
            Icon { glyph: "\uf054"; visible: parent.parent.chevron
                color: root.faint; font.pixelSize: 11 }
        }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }
    // Linha com switch (liga/desliga) — clique em qualquer lugar alterna
    component SwitchRow: Rectangle {
        property string glyph: ""; property string text: ""; property string subtitle: ""
        property bool on: false
        signal tapped()
        Layout.fillWidth: true; height: subtitle !== "" ? 60 : 52; radius: Design.radiusMd
        color: hover.hovered ? root.cardHover : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.rowPressScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        RowLayout { anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 14; spacing: 12
            IconBadge { glyph: parent.parent.glyph; visible: parent.parent.glyph !== ""
                active: parent.parent.on }
            ColumnLayout { Layout.fillWidth: true; spacing: 1
                Label { text: parent.parent.parent.text; font.pixelSize: 13
                    font.weight: Font.Medium; color: root.ink
                    elide: Text.ElideRight; Layout.fillWidth: true }
                Label { text: parent.parent.parent.subtitle; visible: text !== ""
                    font.pixelSize: 11; color: root.muted
                    elide: Text.ElideRight; Layout.fillWidth: true } }
            SwitchPill { on: parent.parent.on }
        }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }
    // Tile de acesso rapido (grade do Inicio)
    component Toggle: Rectangle {
        property string glyph: ""; property string title: ""; property string state: ""
        property bool on: false
        signal tapped()
        Layout.fillWidth: true; height: 92; radius: Design.radiusLg
        color: on ? root.activeBgStrong : hover.hovered ? root.cardHover : root.cardBg
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.cardPressScale : hover.hovered ? Motion.cardHoverScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        ColumnLayout { anchors.fill: parent; anchors.margins: 14; spacing: 0
            IconBadge { glyph: parent.parent.glyph; active: parent.parent.on }
            Item { Layout.fillHeight: true }
            Label { text: parent.parent.title; font.pixelSize: 13
                font.weight: Font.DemiBold; color: root.ink }
            Label { text: parent.parent.state; font.pixelSize: 11
                color: parent.parent.on ? Theme.primary : root.muted
                elide: Text.ElideRight; Layout.fillWidth: true }
        }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }
    // Slider arrastavel: icone, nome + valor, trilho grosso com thumb
    component SliderRow: RowLayout {
        id: sliderRoot
        property string glyph: ""; property string name: ""; property real value: 0
        signal moved(real v)
        spacing: 12
        IconBadge { glyph: sliderRoot.glyph; visible: sliderRoot.glyph !== "" }
        ColumnLayout { Layout.fillWidth: true; spacing: 5
            RowLayout { Layout.fillWidth: true
                Label { text: sliderRoot.name; font.pixelSize: 13
                    font.weight: Font.Medium; color: root.ink
                    elide: Text.ElideRight; Layout.fillWidth: true }
                Label { text: Math.round(sliderRoot.value * 100) + "%"
                    font.pixelSize: 12; color: root.muted } }
            Rectangle { id: track; Layout.fillWidth: true; height: 20; color: "transparent"
                Rectangle { anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 8; radius: 4; color: Design.veil(0.09)
                    Rectangle { height: parent.height; radius: 4; color: Theme.primary
                        width: parent.width; transformOrigin: Item.Left
                        scale: Math.max(0, Math.min(1, sliderRoot.value))
                        Behavior on scale { NumberAnimation { duration: dragArea.pressed ? 0 : Motion.hover
                            easing.type: Motion.easeSettle } } } }
                Rectangle { width: 16; height: 16; radius: 8; color: Design.ink
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - 16,
                        parent.width * Math.max(0, Math.min(1, sliderRoot.value)) - 8))
                    scale: dragArea.pressed ? 1 + (1 - Motion.pressScale) * 3 : dragArea.containsMouse ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
                MouseArea { id: dragArea; anchors.fill: parent; hoverEnabled: true; preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    function setFromX(x) { sliderRoot.moved(Math.max(0, Math.min(1, x / width))) }
                    onPressed: mouse => setFromX(mouse.x)
                    onPositionChanged: mouse => { if (pressed) setFromX(mouse.x) } } } }
    }
    component TransportBtn: Rectangle {
        property string glyph: ""; property bool primary: false; property bool active: false
        signal tapped()
        width: primary ? 58 : 44; height: primary ? 58 : 44; radius: primary ? 19 : 14
        color: primary ? root.ink : active ? root.activeBgStrong
             : hover.hovered ? root.cardHover : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.pressScale : hover.hovered ? Motion.hoverScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        Icon { anchors.centerIn: parent; glyph: parent.glyph
            color: parent.primary ? Theme.onPrimaryColor : parent.active ? Theme.primary : Design.ink
            font.pixelSize: parent.primary ? 20 : 15 }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }
    component EmptyState: ColumnLayout {
        property string glyph: ""; property string text: ""; property string subtitle: ""
        property int minH: 168
        Layout.fillWidth: true; Layout.minimumHeight: minH; spacing: 9
        Item { Layout.fillHeight: true }
        IconBadge { glyph: parent.glyph; size: 56; Layout.alignment: Qt.AlignHCenter }
        Label { text: parent.text; font.pixelSize: 14; font.weight: Font.DemiBold
            color: root.ink; Layout.alignment: Qt.AlignHCenter }
        Label { text: parent.subtitle; visible: text !== ""; font.pixelSize: 12
            color: root.muted; Layout.alignment: Qt.AlignHCenter
            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            Layout.fillWidth: true; Layout.leftMargin: 36; Layout.rightMargin: 36 }
        Item { Layout.fillHeight: true }
    }
    component StatTile: Rectangle {
        property string glyph: ""; property string label: ""; property string value: ""
        property real pct: -1
        Layout.fillWidth: true; height: 96; radius: Design.radiusLg; color: root.cardBg
        ColumnLayout { anchors.fill: parent; anchors.margins: 14; spacing: 4
            RowLayout { spacing: 7
                Icon { glyph: parent.parent.parent.glyph; font.pixelSize: 12; color: root.muted }
                Label { text: parent.parent.parent.label; font.pixelSize: 11
                    font.weight: Font.DemiBold; color: root.muted; font.letterSpacing: 1 } }
            Label { text: parent.parent.value; font.pixelSize: 24
                font.weight: Font.DemiBold; color: root.ink
                elide: Text.ElideRight; Layout.fillWidth: true }
            Item { Layout.fillHeight: true }
            Rectangle { Layout.fillWidth: true; height: 5; radius: 2.5
                color: Design.veil(0.09); visible: parent.parent.pct >= 0
                Rectangle { height: parent.height; radius: 2.5; color: Theme.primary
                    width: parent.width; transformOrigin: Item.Left
                    scale: Math.max(0, Math.min(1, parent.parent.parent.pct / 100))
                    Behavior on scale { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } } }
        }
    }
    // Grafico de historico (60s): Canvas enxuto, redesenha a 1 Hz
    // quando o historico muda. Escala fixa 0-100, sem maquiagem.
    component InfoRow: RowLayout {
        property string label: ""; property string value: ""
        Layout.fillWidth: true; spacing: 12
        Label { text: parent.label; font.pixelSize: 13; color: root.muted
            Layout.preferredWidth: 130 }
        Label { text: parent.value; font.pixelSize: 13; font.weight: Font.Medium
            color: root.ink; elide: Text.ElideRight; Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight }
    }
    component IconBtn: Rectangle {
        property string glyph: ""
        signal tapped()
        width: 34; height: 34; radius: 11
        color: hover.hovered ? root.cardHover : root.cardBg
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.pressScale : hover.hovered ? Motion.hoverScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        Icon { anchors.centerIn: parent; glyph: parent.glyph; font.pixelSize: 13; color: root.ink }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }

    Rectangle {
        id: panel
        anchors.fill: parent; radius: Config.panelRadius; color: Theme.panelColor
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
        transformOrigin: Item.Top
        transform: Translate { y: root.open ? 0 : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
            Behavior on y { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } } }
        Behavior on opacity { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        Behavior on scale { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } }

        RowLayout {
            anchors.fill: parent; anchors.margins: Design.panelPad; spacing: Design.space5
            // NAVEGACAO unica no estilo das configuracoes completas:
            // busca + lista texto com icone, grupos Menu e Configuracoes
            ColumnLayout {
                Layout.preferredWidth: 214; Layout.maximumWidth: 214
                Layout.fillHeight: true; spacing: 6
                RowLayout { spacing: Design.space2
                    Image { source: Config.logoSource(Config.logoDistro)
                        width: 19; height: 19; sourceSize.width: 38
                        fillMode: Image.PreserveAspectFit }
                    Label { text: "Sirius"; font.pixelSize: 18; font.weight: Font.DemiBold; color: root.ink } }
                Rectangle { Layout.fillWidth: true; height: 38; radius: Design.radiusMd; color: Design.inset
                    Icon { glyph: "\uf002"; font.pixelSize: 12; color: root.faint
                        anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter }
                    TextInput { id: navSearch; anchors.fill: parent; anchors.leftMargin: 34; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter; color: root.ink
                        font.family: Config.fontFamily; font.pixelSize: 13
                        onTextChanged: root.searchQuery = text
                        onAccepted: if (root.searchResults.length > 0)
                            root.goSearchResult(root.searchResults[0])
                        Label { anchors.verticalCenter: parent.verticalCenter
                            visible: opacity > 0.01; opacity: navSearch.text === "" ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                            text: I18n.tr("Buscar…"); color: root.muted } } }
                Item { Layout.fillWidth: true; Layout.fillHeight: true
                Flickable { id: navFlick; anchors.fill: parent; anchors.rightMargin: 8; clip: true
                    contentHeight: navCol.implicitHeight; boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout { id: navCol; width: parent.width; spacing: 2
                        Label { text: root.searchQuery.trim() !== "" ? I18n.tr("RESULTADOS") : "MENU"
                            font.pixelSize: 10; font.weight: Font.DemiBold
                            color: root.faint; font.letterSpacing: 1.2; Layout.topMargin: 6; Layout.bottomMargin: 2 }
                        // Resultados da busca unificada: lista unica,
                        // grupo como rotulo discreto a direita.
                        Repeater { model: root.searchQuery.trim() !== "" ? root.searchResults : []
                            Rectangle { required property var modelData
                                required property int index
                                Layout.fillWidth: true; height: 40; radius: 13
                                readonly property bool active: root.tab === modelData.id
                                color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24)
                                     : resHover.hovered ? Design.veil(0.07) : "transparent"
                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                scale: resMa.pressed ? Motion.rowPressScale : 1
                                Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                HoverHandler { id: resHover }
                                RowLayout { anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 10
                                    Icon { glyph: modelData.glyph; font.pixelSize: 14; color: active ? Theme.primary : root.muted }
                                    Label { text: modelData.title; font.pixelSize: 13; font.weight: active ? Font.Medium : Font.Normal; color: active ? root.ink : root.muted; Layout.fillWidth: true; elide: Text.ElideRight }
                                    Label { text: modelData.group; font.pixelSize: 10; color: root.faint } }
                                MouseArea { id: resMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.goSearchResult(modelData) } } }
                        ColumnLayout { visible: root.searchQuery.trim() !== "" && root.searchResults.length === 0
                            Layout.fillWidth: true; Layout.topMargin: 18; spacing: 6
                            Icon { glyph: "\uf002"; font.pixelSize: 18; color: root.faint
                                Layout.alignment: Qt.AlignHCenter }
                            Label { text: I18n.tr("Nada encontrado"); font.pixelSize: 13
                                font.weight: Font.Medium; color: root.muted
                                Layout.alignment: Qt.AlignHCenter }
                            Label { text: I18n.tr("Tenta outro termo."); font.pixelSize: 12
                                color: root.faint; Layout.alignment: Qt.AlignHCenter } }
                        Repeater { model: root.searchQuery.trim() === "" ? root.tabs : []
                            Rectangle { required property var modelData
                                required property int index
                                Layout.fillWidth: true; height: 40; radius: 13
                                readonly property bool active: root.tab === modelData.id
                                color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24)
                                     : navHover.hovered ? Design.veil(0.07) : "transparent"
                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                scale: navMa.pressed ? Motion.rowPressScale : 1
                                Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                opacity: root.open ? 1 : 0
                                transform: Translate { x: root.open ? 0 : -Motion.itemShift
                                    Behavior on x { SequentialAnimation {
                                        PauseAnimation { duration: root.open ? Math.min(index, 10) * Motion.stagger : 0 }
                                        NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                            easing.type: root.open ? Motion.easeSettle : Motion.easeExit } } } }
                                Behavior on opacity { SequentialAnimation {
                                    PauseAnimation { duration: root.open ? Math.min(index, 10) * Motion.stagger : 0 }
                                    NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                        easing.type: root.open ? Motion.easeOut : Motion.easeExit } } }
                                HoverHandler { id: navHover }
                                RowLayout { anchors.fill: parent; anchors.leftMargin: 12; spacing: 10
                                    Icon { glyph: modelData.glyph; font.pixelSize: 14; color: active ? Theme.primary : root.muted }
                                    Label { text: modelData.title; font.pixelSize: 13; font.weight: active ? Font.Medium : Font.Normal; color: active ? root.ink : root.muted; Layout.fillWidth: true } }
                                MouseArea { id: navMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.tab = modelData.id; navSearch.text = "" } } } }
                        Label { visible: root.searchQuery.trim() === ""
                            text: I18n.tr("CONFIGURAÇÕES"); font.pixelSize: 10; font.weight: Font.DemiBold
                            color: root.faint; font.letterSpacing: 1.2; Layout.topMargin: 12; Layout.bottomMargin: 2 }
                        Repeater { model: root.searchQuery.trim() === "" ? settingsContent.sections : []
                            Rectangle { required property var modelData
                                required property int index
                                Layout.fillWidth: true; height: 40; radius: 13
                                visible: true
                                readonly property bool active: root.tab === "cfg:" + modelData.id
                                color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24)
                                     : cfgHover.hovered ? Design.veil(0.07) : "transparent"
                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                scale: cfgMa.pressed ? Motion.rowPressScale : 1
                                Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                opacity: root.open ? 1 : 0
                                transform: Translate { x: root.open ? 0 : -Motion.itemShift
                                    Behavior on x { SequentialAnimation {
                                        PauseAnimation { duration: root.open ? Math.min(index + 6, 12) * Motion.stagger : 0 }
                                        NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                            easing.type: root.open ? Motion.easeSettle : Motion.easeExit } } } }
                                Behavior on opacity { SequentialAnimation {
                                    PauseAnimation { duration: root.open ? Math.min(index + 6, 12) * Motion.stagger : 0 }
                                    NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                        easing.type: root.open ? Motion.easeOut : Motion.easeExit } } }
                                HoverHandler { id: cfgHover }
                                RowLayout { anchors.fill: parent; anchors.leftMargin: 12; spacing: 10
                                    Icon { glyph: modelData.glyph; font.pixelSize: 14; color: active ? Theme.primary : root.muted }
                                    Label { text: modelData.title; font.pixelSize: 13; font.weight: active ? Font.Medium : Font.Normal; color: active ? root.ink : root.muted; Layout.fillWidth: true } }
                                MouseArea { id: cfgMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.tab = "cfg:" + modelData.id; navSearch.text = "" } } } }
                    } }
                // Affordance de rolagem: trilho + thumb e fades nas
                // pontas enquanto houver itens fora da dobra.
                Rectangle { anchors.right: parent.right; anchors.top: parent.top
                    anchors.bottom: parent.bottom; width: 4; radius: 2
                    color: Design.veil(0.05)
                    visible: opacity > 0.01
                    opacity: navFlick.contentHeight > navFlick.height ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                    Rectangle { width: parent.width; radius: 2; color: Design.veil(0.24)
                        height: Math.max(28, parent.height * navFlick.visibleArea.heightRatio)
                        y: (parent.height - height) * (navFlick.contentHeight > navFlick.height
                            ? navFlick.contentY / (navFlick.contentHeight - navFlick.height) : 0) } }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: parent.top; height: 22
                    visible: opacity > 0.01
                    opacity: navFlick.contentY > 4 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                    gradient: Gradient { GradientStop { position: 0; color: Design.veil(0.10) }
                        GradientStop { position: 1; color: "transparent" } } }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right
                    anchors.bottom: parent.bottom; height: 26
                    visible: opacity > 0.01
                    opacity: navFlick.contentHeight > navFlick.height
                        && navFlick.contentY < navFlick.contentHeight - navFlick.height - 4 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                    gradient: Gradient { GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: Design.veil(0.12) } }
                    Icon { glyph: "\uf078"; font.pixelSize: 10; color: root.muted
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 2 } }
                }
                Label { text: "Sirius Shell"; font.pixelSize: Design.textCaption; color: root.faint }
            }
            Rectangle { Layout.fillHeight: true; width: 1; color: Design.hairline }
            // CONTEUDO
            ColumnLayout {
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14
                RowLayout { Layout.fillWidth: true; spacing: 12
                    ColumnLayout { id: headerCol; spacing: 1
                        transform: Translate { id: headerShift }
                        Label { text: root.titleFor(root.tab); font.pixelSize: Design.textHeading
                            font.weight: Font.DemiBold; color: root.ink }
                        Label { text: root.subFor(root.tab); font.pixelSize: Design.textSmall; color: root.muted } }
                    Item { Layout.fillWidth: true }
                    IconBtn { glyph: "\uf00d"; onTapped: root.close() }
                }
                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Flickable {
                        id: flick
                        visible: !root.isCfg
                        anchors.fill: parent; anchors.rightMargin: 10
                        contentHeight: content.implicitHeight; clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        opacity: 1
                        transform: Translate { id: contentShift }
                        ParallelAnimation { id: contentFade
                            NumberAnimation { target: flick; property: "opacity"
                                from: 0; to: 1; duration: Motion.content; easing.type: Motion.easeOut }
                            NumberAnimation { target: contentShift; property: "y"
                                from: Motion.tabShift * root.tabDir; to: 0
                                duration: Motion.content; easing.type: Motion.easeSettle }
                            NumberAnimation { target: settingsContent; property: "opacity"
                                from: 0; to: 1; duration: Motion.content; easing.type: Motion.easeOut }
                            NumberAnimation { target: settingsShift; property: "y"
                                from: Motion.tabShift * root.tabDir; to: 0
                                duration: Motion.content; easing.type: Motion.easeSettle }
                            NumberAnimation { target: headerCol; property: "opacity"
                                from: 0; to: 1; duration: Motion.content; easing.type: Motion.easeOut }
                            NumberAnimation { target: headerShift; property: "y"
                                from: Motion.itemShift * root.tabDir; to: 0
                                duration: Motion.content; easing.type: Motion.easeSettle } }
                        ColumnLayout {
                            id: content
                            width: flick.width; spacing: 14

                            // INICIO
                            ColumnLayout { visible: root.tab === "home"; spacing: 14; Layout.fillWidth: true
                                SectionLabel { text: I18n.tr("ACESSO RÁPIDO") }
                                GridLayout { columns: 3; columnSpacing: 10; rowSpacing: 10; Layout.fillWidth: true
                                    Toggle { glyph: "\uf1eb"; title: "Wi-Fi"; on: root.wifiState === "enabled"
                                        state: on ? I18n.tr("Ligado") : I18n.tr("Desligado")
                                        onTapped: { Quickshell.execDetached(["nmcli", "radio", "wifi", on ? "off" : "on"]); refreshTimer.restart() } }
                                    Toggle { glyph: "\uf294"; title: "Bluetooth"; on: root.btState === "yes"
                                        state: on ? I18n.tr("Ligado") : I18n.tr("Desligado")
                                        onTapped: { Quickshell.execDetached(["bluetoothctl", "power", on ? "off" : "on"]); refreshTimer.restart() } }
                                    Toggle { glyph: "\uf186"; title: I18n.tr("Noturno"); on: root.night
                                        state: on ? I18n.tr("Ligado") : I18n.tr("Desligado")
                                        onTapped: { root.night = !root.night
                                            if (root.night) Quickshell.execDetached(["hyprsunset", "-t", "3500"])
                                            else Quickshell.execDetached(["pkill", "-x", "hyprsunset"]) } }
                                    Toggle { glyph: "\uf1f6"; title: I18n.tr("Não perturbe"); on: Config.dnd
                                        state: on ? I18n.tr("Ligado") : I18n.tr("Desligado")
                                        onTapped: Config.set("dnd", !Config.dnd) }
                                    Toggle { glyph: "\uf028"; title: I18n.tr("Mudo"); on: !!(root.sink && root.sink.audio && root.sink.audio.muted)
                                        state: on ? I18n.tr("Silenciado") : I18n.tr("Som ativo")
                                        onTapped: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted }
                                    Toggle { glyph: "\uf001"; title: I18n.tr("Mídia"); on: !!(root.player && root.player.isPlaying)
                                        state: root.player ? (root.player.trackTitle || "Pausado") : I18n.tr("Nada tocando")
                                        onTapped: root.tab = "media" }
                                }
                                SectionLabel { text: I18n.tr("SOM E TELA") }
                                Card {
                                    SliderRow { glyph: "\uf028"; name: I18n.tr("Volume"); Layout.fillWidth: true
                                        value: root.sink && root.sink.audio ? root.sink.audio.volume : 0
                                        onMoved: v => { if (root.sink && root.sink.audio) root.sink.audio.volume = v } }
                                    Divider { visible: root.brightness >= 0 }
                                    SliderRow { glyph: "\uf185"; name: I18n.tr("Brilho"); Layout.fillWidth: true
                                        visible: root.brightness >= 0
                                        value: root.brightness >= 0 ? root.brightness / 100 : 0
                                        onMoved: v => { root.brightness = Math.round(v * 100)
                                            Quickshell.execDetached(["brightnessctl", "-c", "backlight", "set", Math.round(v * 100) + "%"]) } }
                                    Label { visible: root.brightness === -1
                                        text: I18n.tr("Brilho indisponível neste monitor")
                                        font.pixelSize: 11; color: root.muted; Layout.fillWidth: true }
                                }
                                ListCard {
                                    RowBtn { glyph: "\uf013"; text: I18n.tr("Configurações completas")
                                        subtitle: I18n.tr("Wallpaper, temas e aparência"); chevron: true
                                        onTapped: root.tab = "cfg:tema" }
                                }
                            }
                            // MIDIA
                            ColumnLayout { visible: root.tab === "media"; spacing: 14; Layout.fillWidth: true
                                Card { pad: 18
                                    RowLayout { spacing: 18; Layout.fillWidth: true
                                        Rectangle { width: 128; height: 128; radius: 18
                                            color: root.insetBg; clip: true
                                            Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                                                source: root.player ? (root.player.trackArtUrl || "") : ""
                                                visible: source !== "" }
                                            Icon { anchors.centerIn: parent; glyph: "\uf001"
                                                font.pixelSize: 34; color: root.faint
                                                visible: !root.player || !root.player.trackArtUrl } }
                                        ColumnLayout { Layout.fillWidth: true; spacing: 5
                                            Rectangle { radius: 8; color: root.activeBg
                                                implicitWidth: appLabel.implicitWidth + 16; implicitHeight: 22
                                                visible: !!(root.player && root.player.identity)
                                                Label { id: appLabel; anchors.centerIn: parent
                                                    text: root.player ? (root.player.identity || "") : ""
                                                    font.pixelSize: 11; font.weight: Font.DemiBold
                                                    color: Theme.primary } }
                                            Label { text: root.player ? (root.player.trackTitle || I18n.tr("Nada Reproduzindo")) : I18n.tr("Nada Reproduzindo")
                                                font.pixelSize: 19; font.weight: Font.DemiBold; color: root.ink
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Label { text: root.player ? (root.player.trackArtist || "") : I18n.tr("Iniciar reprodução em um app MPRIS")
                                                font.pixelSize: 13; color: root.muted
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Label { text: root.player ? (root.player.trackAlbum || "") : ""
                                                visible: text !== ""; font.pixelSize: 12; color: root.faint
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Item { Layout.fillHeight: true }
                                            Label { font.pixelSize: 12; color: root.muted
                                                text: root.player && root.player.isPlaying ? I18n.tr("Tocando agora") : I18n.tr("Pausado") }
                                        }
                                    }
                                    ColumnLayout { spacing: 4; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 22; color: "transparent"
                                            Rectangle { anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width; height: 7; radius: 3.5
                                                color: Design.veil(0.09)
                                                Rectangle { height: parent.height; radius: 3.5; color: Theme.primary
                                                    width: parent.width; transformOrigin: Item.Left
                                                    scale: root.player && root.player.length > 0
                                                        ? Math.min(1, root.player.position / root.player.length) : 0
                                                    Behavior on scale { NumberAnimation { duration: seekArea.pressed ? 0 : Motion.hover
                                                        easing.type: Motion.easeSettle } } } }
                                            Rectangle { width: 14; height: 14; radius: 7; color: root.ink
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: !!(root.player && root.player.length > 0)
                                                x: Math.max(0, Math.min(parent.width - 14,
                                                    parent.width * (root.player && root.player.length > 0
                                                        ? root.player.position / root.player.length : 0) - 7))
                                                scale: seekArea.pressed ? 1 + (1 - Motion.pressScale) * 3 : seekArea.containsMouse ? Motion.hoverScale : 1
                                                Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
                                            MouseArea { id: seekArea; anchors.fill: parent; hoverEnabled: true; preventStealing: true
                                                cursorShape: Qt.PointingHandCursor
                                                function seek(x) { if (root.player && root.player.canSeek)
                                                    root.player.position = Math.max(0, Math.min(1, x / width)) * root.player.length }
                                                onPressed: mouse => seek(mouse.x)
                                                onPositionChanged: mouse => { if (pressed) seek(mouse.x) } } }
                                        RowLayout { Layout.fillWidth: true
                                            Label { text: root.fmtTime(root.player ? root.player.position : 0)
                                                font.pixelSize: 11; color: root.muted }
                                            Item { Layout.fillWidth: true }
                                            Label { text: root.fmtTime(root.player ? root.player.length : 0)
                                                font.pixelSize: 11; color: root.muted } }
                                    }
                                    RowLayout { Layout.alignment: Qt.AlignHCenter; spacing: 10
                                        TransportBtn { glyph: "\uf074"
                                            active: !!(root.player && root.player.shuffle)
                                            onTapped: if (root.player && root.player.shuffleSupported)
                                                root.player.shuffle = !root.player.shuffle }
                                        TransportBtn { glyph: "\uf048"
                                            onTapped: if (root.player) root.player.previous() }
                                        TransportBtn { primary: true
                                            glyph: root.player && root.player.isPlaying ? "\uf04c" : "\uf04b"
                                            onTapped: if (root.player) root.player.togglePlaying() }
                                        TransportBtn { glyph: "\uf051"
                                            onTapped: if (root.player) root.player.next() }
                                        TransportBtn { glyph: "\uf01e"
                                            active: !!(root.player && root.player.loopState !== 0)
                                            onTapped: if (root.player && root.player.loopSupported)
                                                root.player.loopState = root.player.loopState === 0 ? 2 : 0 }
                                    }
                                }
                                Card {
                                    SliderRow { glyph: "\uf028"; name: I18n.tr("Volume"); Layout.fillWidth: true
                                        value: root.sink && root.sink.audio ? root.sink.audio.volume : 0
                                        onMoved: v => { if (root.sink && root.sink.audio) root.sink.audio.volume = v } }
                                }
                            }
                            // AUDIO
                            ColumnLayout { visible: root.tab === "audio"; spacing: 14; Layout.fillWidth: true
                                SectionLabel { text: I18n.tr("SAÍDA") }
                                Card {
                                    RowLayout { spacing: 12; Layout.fillWidth: true
                                        IconBadge { glyph: "\uf028"
                                            active: !!(root.sink && root.sink.audio && !root.sink.audio.muted) }
                                        ColumnLayout { Layout.fillWidth: true; spacing: 1
                                            Label { text: root.sink ? (root.sink.description || root.sink.name || "") : I18n.tr("Sem dispositivo")
                                                font.pixelSize: 13; font.weight: Font.Medium; color: root.ink
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Label { text: I18n.tr("Saída padrão"); font.pixelSize: 11; color: root.muted } }
                                    }
                                    SliderRow { glyph: ""; name: I18n.tr("Volume"); Layout.fillWidth: true
                                        value: root.sink && root.sink.audio ? root.sink.audio.volume : 0
                                        onMoved: v => { if (root.sink && root.sink.audio) root.sink.audio.volume = v } }
                                    Divider {}
                                    SwitchRow { glyph: "\uf026"; text: I18n.tr("Mutar saída")
                                        subtitle: root.sink && root.sink.audio && root.sink.audio.muted ? I18n.tr("Som silenciado") : I18n.tr("Som ativo")
                                        on: !!(root.sink && root.sink.audio && root.sink.audio.muted)
                                        onTapped: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted }
                                }
                                SectionLabel { text: I18n.tr("ENTRADA") }
                                Card {
                                    SwitchRow { glyph: "\uf130"; text: I18n.tr("Mutar microfone")
                                        subtitle: root.source ? (root.source.description || root.source.name || I18n.tr("Microfone padrão")) : I18n.tr("Sem microfone")
                                        on: !!(root.source && root.source.audio && root.source.audio.muted)
                                        onTapped: if (root.source && root.source.audio) root.source.audio.muted = !root.source.audio.muted }
                                }
                                SectionLabel { text: I18n.tr("APPS TOCANDO") }
                                Card {
                                    Repeater { model: Pipewire.nodes.values.filter(n => n.isStream && n.audio)
                                        SliderRow { required property var modelData; glyph: "\uf001"; Layout.fillWidth: true
                                            name: modelData.description || modelData.name || "stream"
                                            value: modelData.audio ? modelData.audio.volume : 0
                                            onMoved: v => { if (modelData.audio) modelData.audio.volume = v } } }
                                    EmptyState { glyph: "\uf001"; text: I18n.tr("Nenhum app tocando")
                                        subtitle: I18n.tr("Streams de áudio aparecem aqui")
                                        visible: Pipewire.nodes.values.filter(n => n.isStream && n.audio).length === 0 }
                                }
                            }
                            // TELA
                            ColumnLayout { visible: root.tab === "display"; spacing: 14; Layout.fillWidth: true
                                Card { pad: 20
                                    RowLayout { spacing: 18; Layout.fillWidth: true
                                        IconBadge { glyph: "\uf108"; size: 64; active: root.night }
                                        ColumnLayout { Layout.fillWidth: true; spacing: 3
                                            Label { text: I18n.tr("Tela"); font.pixelSize: 20
                                                font.weight: Font.DemiBold; color: root.ink }
                                            Label { text: I18n.tr("Brilho e modo noturno")
                                                font.pixelSize: 12; color: root.muted }
                                            Label { font.pixelSize: 12; color: Theme.primary
                                                text: (root.brightness >= 0
                                                        ? I18n.tr("Brilho") + " " + root.brightness + "%"
                                                        : I18n.tr("Brilho indisponível neste monitor"))
                                                    + " · " + I18n.tr("Modo noturno") + " "
                                                    + (root.night ? I18n.tr("Ligado") : I18n.tr("Desligado")) } }
                                    }
                                }
                                SectionLabel { text: I18n.tr("BRILHO") }
                                Card {
                                    SliderRow { glyph: "\uf185"; name: I18n.tr("Brilho"); Layout.fillWidth: true
                                        visible: root.brightness >= 0
                                        value: root.brightness >= 0 ? root.brightness / 100 : 0
                                        onMoved: v => { root.brightness = Math.round(v * 100)
                                            Quickshell.execDetached(["brightnessctl", "-c", "backlight", "set", Math.round(v * 100) + "%"]) } }
                                    Label { visible: root.brightness === -1
                                        text: I18n.tr("Brilho indisponível neste monitor")
                                        font.pixelSize: 11; color: root.muted; Layout.fillWidth: true }
                                }
                                SectionLabel { text: I18n.tr("APARÊNCIA") }
                                ListCard {
                                    SwitchRow { glyph: "\uf186"; text: I18n.tr("Modo noturno")
                                        subtitle: I18n.tr("Temperatura quente (3500K)")
                                        on: root.night
                                        onTapped: { root.night = !root.night
                                            if (root.night) Quickshell.execDetached(["hyprsunset", "-t", "3500"])
                                            else Quickshell.execDetached(["pkill", "-x", "hyprsunset"]) } }
                                    RowBtn { glyph: "\uf03e"; text: I18n.tr("Wallpaper e temas")
                                        subtitle: I18n.tr("Trocar papel de parede e esquema de cores"); chevron: true
                                        onTapped: root.tab = "cfg:tema" }
                                }
                            }
                            // SISTEMA: telemetria ao vivo (1 Hz, so com
                            // a aba aberta; sem botao Atualizar, o
                            // stream e o relogio)
                            ColumnLayout { visible: root.tab === "system"; spacing: 14; Layout.fillWidth: true
                                RowLayout { spacing: 10; Layout.fillWidth: true
                                    StatTile { glyph: "\uf2db"; label: "CPU"
                                        value: root.fmtPct(root.tele ? root.tele.cpu : null)
                                        pct: root.tele && root.tele.cpu !== null ? root.tele.cpu : -1 }
                                    StatTile { glyph: "\uf1c0"; label: "RAM"
                                        value: root.fmtPct(root.tele && root.tele.mem ? root.tele.mem.pct : null)
                                        pct: root.tele && root.tele.mem ? root.tele.mem.pct : -1 }
                                    // GPU: ocupacao so se o driver expoe
                                    // (gpu_busy_percent); sem ela, VRAM
                                    // rotulada VRAM -- nunca fingir
                                    // ocupacao a partir de memoria.
                                    StatTile { glyph: "\uf108"; label: "GPU"
                                        value: root.gpuTileValue()
                                        pct: root.gpuTilePct() }
                                }
                                SectionLabel { text: I18n.tr("HISTÓRICO (60S)") }
                                Card {
                                    RowLayout { Layout.fillWidth: true
                                        Label { text: "CPU"; font.pixelSize: 11; font.weight: Font.DemiBold
                                            color: root.muted; Layout.fillWidth: true }
                                        Label { text: I18n.tr("Pico") + " " + root.histPeak(root.cpuHist)
                                            font.pixelSize: 11; color: root.muted } }
                                    Sparkline { values: root.cpuHist }
                                    RowLayout { Layout.fillWidth: true
                                        Label { text: "RAM"; font.pixelSize: 11; font.weight: Font.DemiBold
                                            color: root.muted; Layout.fillWidth: true }
                                        Label { text: I18n.tr("Pico") + " " + root.histPeak(root.ramHist)
                                            font.pixelSize: 11; color: root.muted } }
                                    Sparkline { values: root.ramHist
                                        lineColor: Theme.secondary }
                                }
                                SectionLabel { text: I18n.tr("NÚCLEOS") }
                                Card {
                                    Label { visible: !root.tele || !root.tele.cores || root.tele.cores.length === 0
                                        text: I18n.tr("indisponível"); font.pixelSize: 12; color: root.muted }
                                    GridLayout { columns: 2; columnSpacing: 22; rowSpacing: 7
                                        Layout.fillWidth: true
                                        visible: !!(root.tele && root.tele.cores && root.tele.cores.length > 0)
                                        Repeater { model: root.tele && root.tele.cores ? root.tele.cores : []
                                            MeterRow { required property var modelData
                                                required property int index
                                                label: "CPU" + index
                                                pct: modelData === null ? -1 : modelData
                                                value: root.fmtPct(modelData) } } }
                                    InfoRow { visible: !!(root.tele && root.tele.freq_mhz)
                                        label: I18n.tr("Frequência média")
                                        value: root.tele && root.tele.freq_mhz
                                            ? (root.tele.freq_mhz >= 1000
                                                ? (root.tele.freq_mhz / 1000).toFixed(2) + " GHz"
                                                : root.tele.freq_mhz + " MHz") : "—" }
                                    InfoRow { visible: !!(root.tele
                                            && root.tele.cpu_temp !== null
                                            && root.tele.cpu_temp !== undefined)
                                        label: I18n.tr("Temperatura")
                                        value: root.tele
                                            && root.tele.cpu_temp !== null
                                            && root.tele.cpu_temp !== undefined
                                            ? root.tele.cpu_temp.toFixed(1) + " °C" : "—" }
                                }
                                SectionLabel { text: I18n.tr("MEMÓRIA") }
                                Card {
                                    MeterRow { label: I18n.tr("Usada")
                                        pct: root.tele && root.tele.mem ? root.tele.mem.pct : -1
                                        value: root.tele && root.tele.mem
                                            ? root.fmtBytes(root.tele.mem.used) + " / " + root.fmtBytes(root.tele.mem.total) : "—" }
                                    InfoRow { label: "Cache"
                                        value: root.tele && root.tele.mem ? root.fmtBytes(root.tele.mem.cache) : "—" }
                                    Divider {}
                                    InfoRow { label: "Buffers"
                                        value: root.tele && root.tele.mem ? root.fmtBytes(root.tele.mem.buffers) : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Disponível")
                                        value: root.tele && root.tele.mem ? root.fmtBytes(root.tele.mem.available) : "—" }
                                    Divider {}
                                    InfoRow { label: "Swap / zram"
                                        value: root.tele && root.tele.mem && root.tele.mem.swap_total > 0
                                            ? root.fmtBytes(root.tele.mem.swap_used) + " / " + root.fmtBytes(root.tele.mem.swap_total)
                                            : I18n.tr("indisponível") }
                                }
                                SectionLabel { text: "GPU" }
                                Card {
                                    Label { visible: !root.tele || !root.tele.gpu
                                        text: I18n.tr("indisponível")
                                        font.pixelSize: 12; color: root.muted }
                                    ColumnLayout { visible: !!(root.tele && root.tele.gpu)
                                        Layout.fillWidth: true; spacing: 12
                                        InfoRow { label: I18n.tr("Ocupação")
                                            value: root.tele && root.tele.gpu
                                                && root.tele.gpu.busy !== null
                                                && root.tele.gpu.busy !== undefined
                                                ? root.tele.gpu.busy + "%"
                                                : I18n.tr("indisponível") }
                                        Divider {}
                                        MeterRow { label: "VRAM"
                                            pct: root.tele && root.tele.gpu
                                                && root.tele.gpu.vram_pct !== null
                                                && root.tele.gpu.vram_pct !== undefined
                                                ? root.tele.gpu.vram_pct : -1
                                            value: root.tele && root.tele.gpu
                                                && root.tele.gpu.vram_total
                                                ? root.fmtBytes(root.tele.gpu.vram_used)
                                                  + " / " + root.fmtBytes(root.tele.gpu.vram_total)
                                                : I18n.tr("indisponível") }
                                        Divider {}
                                        MeterRow { label: "GTT"
                                            pct: root.tele && root.tele.gpu
                                                && root.tele.gpu.gtt_pct !== null
                                                && root.tele.gpu.gtt_pct !== undefined
                                                ? root.tele.gpu.gtt_pct : -1
                                            value: root.tele && root.tele.gpu
                                                && root.tele.gpu.gtt_total
                                                ? root.fmtBytes(root.tele.gpu.gtt_used)
                                                  + " / " + root.fmtBytes(root.tele.gpu.gtt_total)
                                                : I18n.tr("indisponível") }
                                        Divider {}
                                        InfoRow { label: I18n.tr("Temperatura")
                                            value: root.tele && root.tele.gpu
                                                && root.tele.gpu.temp_c !== null
                                                && root.tele.gpu.temp_c !== undefined
                                                ? root.tele.gpu.temp_c.toFixed(1) + " °C"
                                                : I18n.tr("indisponível") }
                                    }
                                }
                                SectionLabel { text: I18n.tr("REDE") }
                                Card {
                                    InfoRow { label: I18n.tr("Interface")
                                        value: root.tele && root.tele.net ? root.tele.net.iface : I18n.tr("indisponível") }
                                    Divider {}
                                    InfoRow { label: "↓ Download"
                                        value: root.tele && root.tele.net ? root.fmtRate(root.tele.net.down_bps) : "—" }
                                    Divider {}
                                    InfoRow { label: "↑ Upload"
                                        value: root.tele && root.tele.net ? root.fmtRate(root.tele.net.up_bps) : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Total recebido")
                                        value: root.tele && root.tele.net ? root.fmtBytes(root.tele.net.rx_total) : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Total enviado")
                                        value: root.tele && root.tele.net ? root.fmtBytes(root.tele.net.tx_total) : "—" }
                                }
                                SectionLabel { text: I18n.tr("DISCO") }
                                Card {
                                    MeterRow { label: root.tele && root.tele.disk && root.tele.disk.device
                                            ? root.tele.disk.device : "/"
                                        pct: root.tele && root.tele.disk ? root.tele.disk.pct : -1
                                        value: root.tele && root.tele.disk
                                            ? root.fmtBytes(root.tele.disk.used) + " / " + root.fmtBytes(root.tele.disk.total) : "—" }
                                    InfoRow { label: I18n.tr("Leitura")
                                        value: root.tele && root.tele.disk ? root.fmtRate(root.tele.disk.read_bps) : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Escrita")
                                        value: root.tele && root.tele.disk ? root.fmtRate(root.tele.disk.write_bps) : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Livre")
                                        value: root.tele && root.tele.disk ? root.fmtBytes(root.tele.disk.free) : "—" }
                                }
                                SectionLabel { text: I18n.tr("SENSORES") }
                                Card {
                                    Label { visible: !root.tele || !root.tele.temps || root.tele.temps.length === 0
                                        text: I18n.tr("Nenhum sensor de temperatura exposto nesta máquina.")
                                        font.pixelSize: 12; color: root.muted
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Repeater { model: root.tele && root.tele.temps ? root.tele.temps : []
                                        ColumnLayout { required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; spacing: 12
                                            Divider { visible: index > 0 }
                                            InfoRow { label: modelData.name
                                                value: modelData.celsius.toFixed(1) + " °C" } } }
                                }
                                SectionLabel { text: I18n.tr("DETALHES") }
                                Card {
                                    InfoRow { label: I18n.tr("Carga média")
                                        value: root.tele && root.tele.load
                                            ? root.tele.load.map(v => v.toFixed(2)).join("  ") : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Processos")
                                        value: root.tele && root.tele.processes !== null && root.tele.processes !== undefined
                                            ? String(root.tele.processes) : "—" }
                                    Divider {}
                                    InfoRow { label: "Threads"
                                        value: root.tele && root.tele.threads !== null && root.tele.threads !== undefined
                                            ? root.tele.running + " " + I18n.tr("rodando") + " / " + root.tele.threads : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Tempo ligado")
                                        value: root.tele ? root.fmtUptime(root.tele.uptime) : "—" }
                                    Divider {}
                                    InfoRow { label: I18n.tr("Kernel")
                                        value: root.tele ? root.tele.kernel : "—" }
                                }
                            }
                            // REDE
                            ColumnLayout { visible: root.tab === "network"; spacing: 14; Layout.fillWidth: true
                                ListCard {
                                    SwitchRow { glyph: "\uf1eb"; text: "Wi-Fi"
                                        subtitle: root.wifiState === "enabled"
                                            ? (root.connectedSsid() !== "" ? I18n.tr("Conectado a ") + root.connectedSsid() : I18n.tr("Ligado, sem conexão"))
                                            : I18n.tr("Desligado")
                                        on: root.wifiState === "enabled"
                                        onTapped: { Quickshell.execDetached(["nmcli", "radio", "wifi", root.wifiState === "enabled" ? "off" : "on"]); refreshTimer.restart() } }
                                }
                                RowLayout { Layout.fillWidth: true
                                    SectionLabel { text: I18n.tr("REDES DISPONÍVEIS") }
                                    IconBtn { glyph: "\uf021"; onTapped: root.wifiScan(true) } }
                                ListCard {
                                    RowLayout { visible: root.wifiScanning
                                        Layout.fillWidth: true; spacing: 10
                                        Label { text: "\uf021"; font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 13; color: root.muted
                                            RotationAnimation on rotation {
                                                from: 0; to: 360; duration: 900
                                                loops: Animation.Infinite
                                                running: root.wifiScanning } }
                                        Label { text: I18n.tr("Procurando redes…")
                                            font.pixelSize: 13; color: root.muted } }
                                    Label { visible: root.wifiScanDenied
                                        text: I18n.tr("A busca de redes foi negada pelo sistema; mostrando só o que já era conhecido.")
                                        font.pixelSize: 12; color: Theme.error
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Repeater { model: root.wifiNetworks()
                                        RowBtn { required property var modelData
                                            glyph: "\uf1eb"
                                            text: modelData.hidden ? I18n.tr("Rede oculta") : modelData.ssid
                                            subtitle: (modelData.connected
                                                ? I18n.tr("Conectada")
                                                : (modelData.security !== "" ? modelData.security : I18n.tr("Aberta")))
                                                + (modelData.band !== "" ? " • " + modelData.band : "")
                                                + (modelData.connected && modelData.security !== "" ? " • " + modelData.security : "")
                                            signal: modelData.signal
                                            trailing: modelData.signal + "%"
                                            check: modelData.connected
                                            active: modelData.connected
                                            onTapped: root.wifiTap(modelData) } }
                                    EmptyState { glyph: "\uf1eb"; text: I18n.tr("Nenhuma rede encontrada")
                                        subtitle: root.wifiState === "enabled" ? I18n.tr("Toque em atualizar pra reescanear") : I18n.tr("Ligue o Wi-Fi pra ver redes")
                                        visible: root.wifiNetworks().length === 0 && !root.wifiScanning }
                                }
                                Card { visible: root.wifiPendingSsid !== ""
                                    Label { text: I18n.tr("Senha de ") + root.wifiPendingSsid
                                        font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink }
                                    RowLayout { spacing: 10; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 44; radius: 12
                                            color: root.insetBg
                                            TextInput { id: wifiPasswordInput
                                                anchors.fill: parent
                                                anchors.leftMargin: 14; anchors.rightMargin: 14
                                                verticalAlignment: TextInput.AlignVCenter
                                                echoMode: TextInput.Password
                                                color: root.ink; font.pixelSize: 14
                                                onAccepted: root.wifiConnectWithPassword(text) }
                                            Label { anchors.left: parent.left; anchors.leftMargin: 14
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: wifiPasswordInput.text === ""
                                                text: I18n.tr("Senha da rede")
                                                color: root.faint; font.pixelSize: 13 } }
                                        Rectangle { width: 110; height: 44; radius: 12
                                            color: Theme.primary
                                            Label { anchors.centerIn: parent
                                                text: root.wifiConnecting ? "…" : I18n.tr("Conectar")
                                                color: Theme.onPrimaryColor
                                                font.pixelSize: 13; font.weight: Font.DemiBold }
                                            MouseArea { anchors.fill: parent
                                                onClicked: root.wifiConnectWithPassword(wifiPasswordInput.text) } } }
                                    Label { visible: root.wifiError !== ""
                                        text: root.wifiError; color: Theme.error
                                        font.pixelSize: 12; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true } }
                            }
                            // BLUETOOTH
                            ColumnLayout { visible: root.tab === "bluetooth"; spacing: 14; Layout.fillWidth: true
                                ListCard {
                                    SwitchRow { glyph: "\uf294"; text: "Bluetooth"
                                        subtitle: root.btState === "yes" ? I18n.tr("Ligado") : I18n.tr("Desligado")
                                        on: root.btState === "yes"
                                        onTapped: { Quickshell.execDetached(["bluetoothctl", "power", root.btState === "yes" ? "off" : "on"]); refreshTimer.restart() } }
                                }
                                SectionLabel { text: I18n.tr("DISPOSITIVOS PAREADOS") }
                                ListCard {
                                    Repeater { model: root.btDevices()
                                        RowBtn { required property var modelData
                                            glyph: "\uf294"; text: modelData.name
                                            subtitle: modelData.connected ? I18n.tr("Conectado") : modelData.paired ? I18n.tr("Pareado") : I18n.tr("Disponível — toque pra parear")
                                            check: modelData.connected
                                            active: modelData.connected
                                            onTapped: { if (modelData.paired)
                                                    Quickshell.execDetached(["bluetoothctl",
                                                        modelData.connected ? "disconnect" : "connect", modelData.mac])
                                                else Quickshell.execDetached(["sh", "-c",
                                                    "bluetoothctl pair \"$1\" && bluetoothctl trust \"$1\"; bluetoothctl connect \"$1\"",
                                                    "sh", modelData.mac])
                                                refreshTimer.restart() } } }
                                    EmptyState { glyph: "\uf294"; text: I18n.tr("Nenhum dispositivo pareado")
                                        subtitle: I18n.tr("Busque dispositivos pra parear")
                                        visible: root.btDevices().length === 0 }
                                }
                                ListCard {
                                    RowBtn { glyph: "\uf002"; text: I18n.tr("Buscar dispositivos")
                                        subtitle: I18n.tr("Scan de 8 segundos"); chevron: true
                                        onTapped: { Quickshell.execDetached(["sh", "-c", "bluetoothctl --timeout 8 scan on"]); scanTimer.restart() } }
                                }
                            }
                            // CLIMA
                            ColumnLayout { visible: root.tab === "weather"; spacing: 14; Layout.fillWidth: true
                                Card { pad: 20
                                    RowLayout { spacing: 18; Layout.fillWidth: true
                                        IconBadge { glyph: "\uf0c2"; size: 64; active: true }
                                        ColumnLayout { Layout.fillWidth: true; spacing: 2
                                            Label { text: root.weatherTemp()
                                                font.pixelSize: 38; font.weight: Font.DemiBold; color: root.ink }
                                            Label { text: root.weatherCond(); font.pixelSize: 13
                                                color: root.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                            Label { text: Config.weatherCity; visible: Config.weatherCity !== ""
                                                font.pixelSize: 12; color: root.faint } }
                                    }
                                    RowLayout { spacing: 10; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 52; radius: 14; color: root.insetBg
                                            ColumnLayout { anchors.centerIn: parent; spacing: 1
                                                Label { text: I18n.tr("UMIDADE"); font.pixelSize: 10; font.weight: Font.DemiBold
                                                    color: root.muted; font.letterSpacing: 1
                                                    Layout.alignment: Qt.AlignHCenter }
                                                Label { text: root.weatherPart(2); font.pixelSize: 14
                                                    font.weight: Font.DemiBold; color: root.ink
                                                    Layout.alignment: Qt.AlignHCenter } } }
                                        Rectangle { Layout.fillWidth: true; height: 52; radius: 14; color: root.insetBg
                                            ColumnLayout { anchors.centerIn: parent; spacing: 1
                                                Label { text: I18n.tr("VENTO"); font.pixelSize: 10; font.weight: Font.DemiBold
                                                    color: root.muted; font.letterSpacing: 1
                                                    Layout.alignment: Qt.AlignHCenter }
                                                Label { text: root.weatherPart(3); font.pixelSize: 14
                                                    font.weight: Font.DemiBold; color: root.ink
                                                    Layout.alignment: Qt.AlignHCenter } } }
                                    }
                                }
                                Card {
                                    Label { text: I18n.tr("Cidade")
                                        font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink }
                                    RowLayout { spacing: 10; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 44; radius: 12
                                            color: root.insetBg
                                            TextInput { id: weatherCityInput
                                                anchors.fill: parent
                                                anchors.leftMargin: 14; anchors.rightMargin: 14
                                                verticalAlignment: TextInput.AlignVCenter
                                                text: Config.weatherCity
                                                color: root.ink; font.pixelSize: 14
                                                onAccepted: {
                                                    Config.set("weatherCity", text.trim())
                                                    root.weatherData = ""
                                                    if (text.trim() !== "")
                                                        weatherProc.running = true } } }
                                        Rectangle { width: 110; height: 44; radius: 12
                                            color: Theme.primary
                                            Label { anchors.centerIn: parent
                                                text: I18n.tr("Aplicar")
                                                color: Theme.onPrimaryColor
                                                font.pixelSize: 13; font.weight: Font.DemiBold }
                                            MouseArea { anchors.fill: parent
                                                onClicked: weatherCityInput.accepted() } } } }
                                ListCard {
                                    RowBtn { glyph: "\uf021"; text: I18n.tr("Atualizar clima")
                                        visible: Config.weatherCity.trim() !== ""
                                        onTapped: { root.weatherData = ""; weatherProc.running = true } }
                                }
                            }
                            // CALENDARIO
                            ColumnLayout { visible: root.tab === "calendar"; spacing: 14; Layout.fillWidth: true
                                Card { pad: 18
                                    RowLayout { Layout.fillWidth: true; spacing: 10
                                        IconBtn { glyph: "\uf053"; onTapped: root.calOffset-- }
                                        Label { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                                            font.pixelSize: 16; font.weight: Font.DemiBold; color: root.ink
                                            text: root.calTitle() }
                                        IconBtn { glyph: "\uf054"; onTapped: root.calOffset++ }
                                    }
                                    GridLayout { columns: 7; columnSpacing: 4; rowSpacing: 4; Layout.fillWidth: true
                                        Repeater { model: ["D","S","T","Q","Q","S","S"]
                                            Label { required property string modelData; required property int index
                                                text: modelData; font.pixelSize: 11
                                                font.weight: Font.DemiBold; font.letterSpacing: 1
                                                color: index === 0 || index === 6 ? root.faint : root.muted
                                                Layout.alignment: Qt.AlignHCenter } }
                                        Repeater { model: root.calendarCells()
                                            Rectangle { required property var modelData; required property int index
                                                Layout.fillWidth: true; height: 44; radius: 14
                                                color: modelData.today ? Theme.primary
                                                     : dayHover.hovered && modelData.day !== "" ? root.cardHover : "transparent"
                                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                                scale: dayMa.pressed && modelData.day !== "" ? Motion.pressScale : 1
                                                Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                                HoverHandler { id: dayHover }
                                                Label { anchors.centerIn: parent; text: modelData.day || ""
                                                    font.pixelSize: 13
                                                    font.weight: modelData.today ? Font.DemiBold : Font.Normal
                                                    color: modelData.today ? Theme.onPrimaryColor
                                                         : index % 7 === 0 || index % 7 === 6 ? root.muted : root.ink }
                                                MouseArea { id: dayMa; anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: if (modelData.day !== "") root.calOffset = 0 } } } }
                                }
                                ListCard { visible: root.calOffset !== 0
                                    RowBtn { glyph: "\uf073"
                                        text: I18n.tr("Voltar pra hoje"); onTapped: root.calOffset = 0 }
                                }
                            }
                            // NOTIFICACOES
                            ColumnLayout { visible: root.tab === "notifications"; spacing: 14; Layout.fillWidth: true
                                ListCard {
                                    SwitchRow { glyph: "\uf1f6"; text: I18n.tr("Não perturbe")
                                        subtitle: Config.dnd ? I18n.tr("Alertas silenciados") : I18n.tr("Alertas ativos")
                                        on: Config.dnd; onTapped: Config.set("dnd", !Config.dnd) }
                                }
                                SectionLabel { text: I18n.tr("HISTÓRICO") }
                                ColumnLayout { spacing: 8; Layout.fillWidth: true
                                    Repeater { model: root.notifHistory
                                        Rectangle { required property var modelData
                                            Layout.fillWidth: true; radius: 16; color: root.cardBg
                                            implicitHeight: notifRow.implicitHeight + 24
                                            RowLayout { id: notifRow; spacing: 12
                                                anchors.fill: parent; anchors.margins: 12
                                                IconBadge { glyph: "\uf0f3" }
                                                ColumnLayout { Layout.fillWidth: true; spacing: 2
                                                    Label { text: modelData.app || I18n.tr("App")
                                                        font.pixelSize: 11; font.weight: Font.DemiBold
                                                        color: root.muted; font.letterSpacing: 0.8
                                                        elide: Text.ElideRight; Layout.fillWidth: true }
                                                    Label { text: modelData.summary || ""
                                                        font.pixelSize: 13; font.weight: Font.Medium; color: root.ink
                                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                                    Label { text: modelData.body || ""; visible: text !== ""
                                                        font.pixelSize: 12; color: root.muted
                                                        wrapMode: Text.WordWrap; Layout.fillWidth: true } } } } }
                                    Card { visible: root.notifHistory.length === 0
                                        EmptyState { glyph: "\uf0f3"; text: I18n.tr("Nenhuma notificação")
                                            subtitle: Config.notificationsEnabled ? I18n.tr("Tudo limpo por aqui")
                                                : I18n.tr("Servidor da Sirius desligado — notificações via Noctalia por enquanto")
                                            visible: root.notifHistory.length === 0 }
                                    }
                                }
                                ListCard { visible: root.notifHistory.length > 0
                                    RowBtn { glyph: "\uf1f8"
                                        text: I18n.tr("Limpar tudo"); onTapped: root.clearNotifications() }
                                }
                            }
                            // CLIPBOARD
                            ColumnLayout { visible: root.tab === "clipboard"; spacing: 14; Layout.fillWidth: true
                                RowLayout { Layout.fillWidth: true
                                    SectionLabel { text: I18n.tr("HISTÓRICO DE CÓPIAS") }
                                    IconBtn { glyph: "\uf021"; onTapped: clipProc.running = true } }
                                ListCard {
                                    Repeater { model: root.clipData === "" ? [] : root.clipData.split("\n")
                                        RowBtn { required property string modelData
                                            glyph: "\uf0ea"
                                            text: modelData.replace(/^\d+\t/, "")
                                            trailingGlyph: "\uf0c5"
                                            onTapped: { Quickshell.execDetached(["sh", "-c",
                                                "printf %s \"$1\" | cliphist decode | wl-copy", "sh", modelData]); root.close() } } }
                                    EmptyState { glyph: "\uf0ea"; minH: 300; text: I18n.tr("Histórico vazio")
                                        subtitle: I18n.tr("Copie algo e ele aparece aqui")
                                        visible: root.clipData === "" }
                                }
                            }
                            // BATERIA
                            ColumnLayout { visible: root.tab === "battery"; spacing: 14; Layout.fillWidth: true
                                Card { pad: 24
                                    RowLayout { spacing: 20; Layout.fillWidth: true
                                        IconBadge { glyph: "\uf240"; size: 72
                                            active: root.batPercent() >= 0 }
                                        ColumnLayout { Layout.fillWidth: true; spacing: 6
                                            Label { text: root.batPercent() >= 0 ? root.batPercent() + "%" : "—"
                                                font.pixelSize: 42; font.weight: Font.DemiBold; color: root.ink }
                                            Rectangle { Layout.fillWidth: true; height: 8; radius: 4
                                                color: Design.veil(0.09)
                                                Rectangle { height: parent.height; radius: 4; color: Theme.primary
                                                    width: parent.width; transformOrigin: Item.Left
                                                    scale: Math.max(0, Math.min(1, root.batPercent() / 100))
                                                    Behavior on scale { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } } }
                                            Label { text: root.batModel(); font.pixelSize: 12; color: root.muted
                                                elide: Text.ElideRight; Layout.fillWidth: true } }
                                    }
                                }
                                SectionLabel { text: I18n.tr("DETALHES") }
                                Card {
                                    Repeater { model: root.batRows()
                                        InfoRow { required property var modelData
                                            label: modelData.label; value: modelData.value } }
                                    EmptyState { glyph: "\uf240"; minH: 220; text: I18n.tr("Nenhum dispositivo")
                                        subtitle: I18n.tr("Controle ou bateria aparecem aqui")
                                        visible: root.batRows().length === 0 }
                                }
                                ListCard {
                                    RowBtn { glyph: "\uf021"; text: I18n.tr("Atualizar")
                                        onTapped: batProc.running = true }
                                }
                            }
                            // PRIVACIDADE
                            ColumnLayout { visible: root.tab === "privacy"; spacing: 14; Layout.fillWidth: true
                                Card { pad: 20
                                    RowLayout { spacing: 18; Layout.fillWidth: true
                                        IconBadge { glyph: "\uf06e"; size: 64
                                            active: !!(root.source && root.source.audio && root.source.audio.muted) }
                                        ColumnLayout { Layout.fillWidth: true; spacing: 3
                                            Label { text: I18n.tr("Privacidade"); font.pixelSize: 20
                                                font.weight: Font.DemiBold; color: root.ink }
                                            Label { text: I18n.tr("Microfone e alertas")
                                                font.pixelSize: 12; color: root.muted }
                                            Label { font.pixelSize: 12; color: Theme.primary
                                                text: (root.source && root.source.audio && root.source.audio.muted
                                                        ? I18n.tr("Ninguém te ouve agora")
                                                        : I18n.tr("Microfone ativo"))
                                                    + " · " + (Config.dnd
                                                        ? I18n.tr("Alertas silenciados")
                                                        : I18n.tr("Alertas ativos")) } }
                                    }
                                }
                                SectionLabel { text: I18n.tr("MICROFONE") }
                                ListCard {
                                    SwitchRow { glyph: "\uf130"; text: I18n.tr("Mutar microfone")
                                        subtitle: root.source && root.source.audio && root.source.audio.muted
                                            ? I18n.tr("Ninguém te ouve agora") : I18n.tr("Microfone ativo")
                                        on: !!(root.source && root.source.audio && root.source.audio.muted)
                                        onTapped: if (root.source && root.source.audio) root.source.audio.muted = !root.source.audio.muted }
                                }
                                SectionLabel { text: I18n.tr("ALERTAS") }
                                ListCard {
                                    SwitchRow { glyph: "\uf1f6"; text: I18n.tr("Não perturbe")
                                        subtitle: Config.dnd ? I18n.tr("Alertas silenciados") : I18n.tr("Alertas ativos")
                                        on: Config.dnd; onTapped: Config.set("dnd", !Config.dnd) }
                                    SwitchRow { glyph: "\uf0f3"; text: I18n.tr("Servidor da Sirius")
                                        subtitle: Config.notificationsEnabled
                                            ? I18n.tr("Sirius recebe as notificações")
                                            : I18n.tr("Servidor da Sirius desligado")
                                        on: Config.notificationsEnabled
                                        onTapped: Config.set("notificationsEnabled", !Config.notificationsEnabled) }
                                }
                            }
                            Item { height: 2 }
                        }
                    }
                    SettingsContent {
                        id: settingsContent
                        anchors.fill: parent
                        transform: Translate { id: settingsShift }
                        visible: root.isCfg
                        open: root.open && root.isCfg
                        section: root.isCfg ? root.tab.slice(4) : "tema"
                        onWelcomeRequested: { root.open = false
                            root.welcomeRequested() }
                        onCloseRequested: root.open = false
                    }
                    // indicador de rolagem discreto
                    Rectangle { anchors.right: parent.right; anchors.top: parent.top
                        anchors.bottom: parent.bottom; width: 4; radius: 2
                        color: Design.veil(0.05)
                        visible: opacity > 0.01
                        opacity: !root.isCfg && flick.contentHeight > flick.height ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                        Rectangle { width: parent.width; radius: 2
                            color: Design.veil(0.22)
                            height: parent.height * flick.visibleArea.heightRatio
                            y: parent.height * flick.visibleArea.yPosition } }
                }
            }
        }
    }
    function fmtTime(sec) {
        if (!sec || sec <= 0) return "0:00"
        const s = Math.floor(sec)
        return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2)
    }
    function wifiNetworks() { return wifiData }
    function connectedSsid() {
        const nets = wifiNetworks()
        for (const n of nets) if (n.connected) return n.ssid
        return ""
    }
    function btDevices() {
        if (btList === "") return []
        const parts = btList.split("---")
        const parse = t => (t || "").trim().split("\n").filter(l => l.startsWith("Device "))
            .map(l => l.match(/^Device (\S+) (.*)$/)).filter(m => m)
            .map(m => ({ mac: m[1], name: m[2] }))
        const paired = parse(parts[0]); const connected = parts[1] || ""
        const out = paired.map(d => ({ mac: d.mac, name: d.name, paired: true,
                                       connected: connected.includes(d.mac) }))
        for (const d of parse(parts[2]))
            if (!out.some(x => x.mac === d.mac) && !/^[0-9A-F-]{17}$/.test(d.name))
                out.push({ mac: d.mac, name: d.name, paired: false,
                           connected: connected.includes(d.mac) })
        return out
    }
    function fmtBytes(n) {
        if (n === null || n === undefined) return "—"
        const u = ["B", "KiB", "MiB", "GiB", "TiB"]
        let v = n, i = 0
        while (v >= 1024 && i < u.length - 1) { v /= 1024; i++ }
        return (i === 0 ? Math.round(v) : v.toFixed(v >= 100 ? 0 : 1)) + " " + u[i]
    }
    function fmtRate(n) {
        return (n === null || n === undefined) ? "—" : fmtBytes(n) + "/s"
    }
    function gpuTileValue() {
        const g = tele ? tele.gpu : null
        if (!g) return I18n.tr("indisponível")
        if (g.busy !== null && g.busy !== undefined) return g.busy + "%"
        if (g.vram_pct !== null && g.vram_pct !== undefined)
            return "VRAM " + Math.round(g.vram_pct) + "%"
        if (g.temp_c !== null && g.temp_c !== undefined)
            return g.temp_c.toFixed(0) + " °C"
        return I18n.tr("indisponível")
    }
    function gpuTilePct() {
        const g = tele ? tele.gpu : null
        if (!g) return -1
        if (g.busy !== null && g.busy !== undefined) return g.busy
        if (g.vram_pct !== null && g.vram_pct !== undefined) return g.vram_pct
        return -1
    }
    function fmtPct(v) {
        return (v === null || v === undefined) ? "—" : Math.round(v) + "%"
    }
    function fmtUptime(sec) {
        if (sec === null || sec === undefined) return "—"
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600)
        const m = Math.floor(sec % 3600 / 60)
        return (d > 0 ? d + "d " : "") + h + "h " + (m < 10 ? "0" : "") + m + "m"
    }
    function histPeak(hist) {
        if (!hist || hist.length === 0) return "—"
        return Math.round(Math.max.apply(null, hist)) + "%"
    }
    function weatherFields() { return weatherData.split("|") }
    function weatherTemp() {
        if (Config.weatherCity.trim() === "") return "—"
        const f = weatherFields()
        return f.length > 1 && f[1] ? f[1].trim() : (weatherData === "" ? "…" : "—")
    }
    function weatherCond() {
        if (Config.weatherCity.trim() === "") return I18n.tr("Escolha uma cidade")
        if (weatherData === "") return I18n.tr("Carregando…")
        if (weatherData === "erro") return I18n.tr("Sem dados")
        const f = weatherFields()
        return f.length > 1 ? f[0].trim() : weatherData
    }
    function weatherPart(idx) {
        const f = weatherFields()
        return f.length > idx && f[idx] ? f[idx].trim() : "—"
    }
    // Um registro por dispositivo (dev|modelo|pct|estado). O
    // DisplayDevice do UPower e um composto e marcava 100% enquanto a
    // barra mostrava o controle: numero e rotulo tem que ser do mesmo
    // aparelho, entao a manchete prefere dispositivo real ao composto.
    function batDevices() {
        if (batData === "") return []
        let devs = []
        for (const line of batData.split("\n")) {
            const f = line.split("|")
            if (f.length < 3) continue
            const pct = parseInt(f[2])
            if (isNaN(pct)) continue
            const base = f[0].split("/").pop()
            devs.push({ dev: f[0], base: base,
                        model: (f[1] || "").trim(),
                        pct: pct, state: (f[3] || "").trim(),
                        composite: base === "DisplayDevice" })
        }
        return devs
    }
    function batMain() {
        const devs = batDevices()
        for (const d of devs) if (!d.composite) return d
        return devs.length > 0 ? devs[0] : null
    }
    function batPercent() { const d = batMain(); return d ? d.pct : -1 }
    function batModel() {
        const d = batMain()
        if (!d) return I18n.tr("Nenhum dispositivo")
        return d.model !== "" ? d.model : d.base
    }
    function batRows() {
        return batDevices().map(d => ({
            label: d.model !== "" ? d.model : d.base,
            value: d.pct + "%" + (d.state !== "" ? " · " + d.state : "") }))
    }
    function calDate() { const n = new Date(); return new Date(n.getFullYear(), n.getMonth() + calOffset, 1) }
    function calTitle() {
        const d = calDate()
        return [I18n.tr("janeiro"),I18n.tr("fevereiro"),I18n.tr("março"),I18n.tr("abril"),I18n.tr("maio"),I18n.tr("junho"),I18n.tr("julho"),I18n.tr("agosto"),I18n.tr("setembro"),I18n.tr("outubro"),I18n.tr("novembro"),I18n.tr("dezembro")][d.getMonth()]
            + " de " + d.getFullYear()
    }
    function calendarCells() {
        const base = calDate(); const y = base.getFullYear(), m = base.getMonth()
        const first = new Date(y, m, 1).getDay(); const days = new Date(y, m + 1, 0).getDate()
        const now = new Date()
        let cells = []
        for (let i = 0; i < first; i++) cells.push({ day: "", today: false })
        for (let d = 1; d <= days; d++)
            cells.push({ day: d, today: calOffset === 0 && d === now.getDate() })
        return cells
    }
}
