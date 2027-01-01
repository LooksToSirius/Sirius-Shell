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
import "../../services"
import "../settings"
import "../../services"
// Rede de menus estilo Noctalia: painel principal com sidebar de icones,
// conteudo trocando por aba. Transparente com blur, sem bordas coloridas,
// Geist, cantos arredondados, animacoes Motion. Tudo interativo de verdade.
// Acabamento: cards agrupados, linhas densas, hierarquia tipografica,
// estados hover/press/ativo consistentes em todas as abas.
PanelWindow {
    id: root
    property bool open: false
    // Multi-monitor: abre na tela ativa registrada em Screens.
    property var screenOverride: null
    screen: screenOverride
    property bool enteredOnce: false
    // Superficie propria do modulo da barra (decisao 2027-01-01,
    // referencia KDE/Noctalia): clicar wifi/audio/bateria abre
    // so aquela secao, compacta e ancorada na capsula, sem o
    // menu principal inteiro. Botao expandir volta ao menu
    // completo com sidebar e busca, sem fechar.
    property bool compact: false
    // SettingsContent pesado so nasce com secao de configuracao
    // aberta e morre ao fechar o painel: fechado, a shell nao
    // carrega 20 secoes, previews e catalogos na memoria.
    property bool settingsLoaded: false
    // Devolve o heap JS das secoes descarregadas em vez de
    // deixar o coletor segurar as paginas em repouso.
    Timer { id: gcTimer; interval: 1200; onTriggered: gc() }
    onOpenChanged: {
        if (open) { enteredOnce = true; Profile.refresh()
            if (isCfg) settingsLoaded = true
            if (!compact) navSearch.input.forceActiveFocus() }
        else { root.tele = null; settingsLoaded = false
            gcTimer.restart() }
    }
    // Sidebar longa: ao abrir/trocar de aba, o item ativo tem que
    // estar visivel (antes herdava o scroll das configuracoes e o
    // Inicio nascia cortado acima da dobra).
    function scrollNavTo(item) {
        if (!item || compact) return
        const y = item.mapToItem(navCol, 0, 0).y
        const maxY = Math.max(0, navFlick.contentHeight - navFlick.height)
        if (y < navFlick.contentY
                || y + 36 > navFlick.contentY + navFlick.height)
            navFlick.contentY = Math.max(0, Math.min(maxY, y - 8))
    }
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property string tab: "home"
    // Sidebar em rolagem unica: Menu e Configuracoes na mesma
    // lista, separados por rotulos visiveis, sem abas. A busca
    // unificada continua uma so e substitui a lista inteira.
    // Altura por aba (L1): painel do tamanho do conteudo, nao bloco
    // fixo com metade vazia. cfg:* e a mais alta (listas longas).
    readonly property int tabHeight: tab.startsWith("cfg:") ? 820
        : ({ home: 780, media: 520, audio: 700, system: 760,
             network: 700, bluetooth: 700, weather: 640, calendar: 640,
             notifications: 700, clipboard: 700, battery: 620,
             privacy: 620 })[tab] || 700
    // Relogio do card "Agora" (L2): so com o painel aberto.
    property var nowDate: new Date()
    Timer { interval: 1000; repeat: true; running: root.open
        triggeredOnStart: true; onTriggered: root.nowDate = new Date() }
    property int tabDir: 1
    property string prevTab: "home"
    property var notifHistory: []
    signal clearNotifications()
    signal clearNotificationGroup(string app)
    signal openPlayerRequested()
    signal welcomeRequested()
    // Janela mapeada mesmo fechada (mascara vazia, sem teclado,
    // opacidade 0 e blur ignorado pelo ignore_alpha): desmapear
    // jogava fora a cena e reabrir congelava ~450ms remontando
    // texto/layout na Liverpool (medido 2027-01-01, todos os
    // estilos). Prewarm atrasado pra nao atrasar a barra no boot.
    property bool prewarmed: false
    Timer { interval: 2000; running: true
        onTriggered: root.prewarmed = true }
    visible: root.prewarmed || open || panel.opacity > 0.01
    mask: Region { item: root.open || panel.opacity > 0.01 ? panel : null }
    anchors.top: true; anchors.left: true
    // Geometria derivada da tela: 1060 de largura e altura por aba
    // (L1), sempre clampada a tela; trocar de aba anima a altura.
    readonly property int screenW: root.screen ? root.screen.width : 1920
    readonly property int screenH: root.screen ? root.screen.height : 1080
    // Ancora fixa: compacto centrado na capsula clicada,
    // principal centrado na tela.
    readonly property real anchoredX: compact && triggerX >= 0
        ? Math.max(Design.surfaceSide,
            Math.min(screenW - menuW - Design.surfaceSide,
                     triggerX - menuW / 2))
        : Math.max(Design.surfaceSide, (screenW - menuW) / 2)
    readonly property real anchoredY: Design.surfaceTop
    margins.top: anchoredY
    margins.left: anchoredX
    // Inicio Retrato precisa de largura real: sidebar + trilho +
    // coluna de trabalho. Em 1060 a direita nascia espremida,
    // tiles sem rotulo e sliders sobrepostos. Outras abas seguem
    // na largura historica do painel.
    readonly property real menuW: Math.min(compact ? Design.widthCompact
        : tab === "home" ? Design.widthPanelHome
        : Design.widthPanel, screenW - Design.space24 * 2)
    // Inicio cabe inteiro, sem rolagem: altura derivada do
    // conteudo real (perfil + toggles + fileira de atalhos),
    // nao numero fixo. 680 cortava a fileira inferior
    // (Settings/Media/Telemetria) na borda do Flickable;
    // fonte maior, foto de perfil ou brilho disponivel
    // mudam o conteudo e a altura acompanha. Teto e a tela:
    // passando dela, o Flickable rola com scrollbar.
    readonly property real homeH: content.implicitHeight
        + headerCol.implicitHeight + Design.space14
        + Design.panelPad * 2
    readonly property real menuH: Math.min(compact ? Math.min(tabHeight, 720)
        : tab === "home" ? Math.max(680, homeH) : 820,
        screenH - Design.surfaceTop - Design.space24)
    implicitWidth: menuW
    implicitHeight: menuH
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive ? "sirius:panel" : "siriusnoblur:" + "sirius:panel".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    OutsideCatcher { active: root.open; onClicked: root.open = false }
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open && !(settingsLoader.item && settingsLoader.item.capturing)
        onActivated: { if (navSearch.text !== "") navSearch.text = ""; else root.open = false } }
    KeyboardScope { id: keyboardScope; active: root.open
        targetItem: panel }
    Shortcut { sequence: "Tab"; enabled: root.open
        onActivated: keyboardScope.move(1) }
    Shortcut { sequence: "Shift+Tab"; enabled: root.open
        onActivated: keyboardScope.move(-1) }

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
        { id: "media", glyph: "\uf001", title: I18n.tr("Mídia"), sub: I18n.tr("Reproduzindo agora"), keys: "midia musica tocando spotify player reproduzindo fila dispositivos volume" },
        { id: "audio", glyph: "\uf028", title: I18n.tr("Áudio"), sub: I18n.tr("Saída, entrada e apps"), keys: "audio som volume saida entrada microfone apps fone dispositivos mutar" },
        { id: "system", glyph: "\uf21e", title: I18n.tr("Telemetria"), sub: I18n.tr("Uso de recursos"), keys: "sistema telemetria monitor recursos cpu ram gpu memoria processos" },
        { id: "network", glyph: "\uf1eb", title: I18n.tr("Rede"), sub: I18n.tr("Wi-Fi e conexões"), keys: "rede wifi wi-fi conexoes internet esquecer ip dns desconectar salvas" },
        { id: "bluetooth", glyph: "\uf294", title: I18n.tr("Bluetooth"), sub: I18n.tr("Dispositivos pareados"), keys: "bluetooth dispositivos pareados fone bateria esquecer confiar" },
        { id: "weather", glyph: "\uf0c2", title: I18n.tr("Clima"),
          sub: Config.weatherCity !== "" ? Config.weatherCity : I18n.tr("Escolha uma cidade"), keys: "clima tempo previsao cidade temperatura chuva horas dias" },
        { id: "calendar", glyph: "\uf073", title: I18n.tr("Calendário"), sub: I18n.tr("Mês atual"), keys: "calendario mes data agenda lembrete compromisso" },
        { id: "notifications", glyph: "\uf0f3", title: I18n.tr("Notificações"), sub: I18n.tr("Histórico e não perturbe"), keys: "notificacoes historico nao perturbe dnd buscar agrupar" },
        { id: "clipboard", glyph: "\uf0ea", title: I18n.tr("Clipboard"), sub: I18n.tr("Histórico de cópias"), keys: "clipboard area transferencia copias historico fixar apagar buscar" },
        { id: "battery", glyph: "\uf240", title: I18n.tr("Bateria"), sub: I18n.tr("Dispositivos e carga"), keys: "bateria carga dispositivos controle tempo restante saude" },
        { id: "privacy", glyph: "\uf06e", title: I18n.tr("Privacidade"), sub: I18n.tr("Microfone e alertas"), keys: "privacidade microfone camera alertas tela usando" },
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
        const menuLabel = normSearch(I18n.tr("Monitoramento"))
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
                group: I18n.tr("Monitoramento"), score: sc, order: out.length })
        }
        for (const sec of SettingsCatalog.sections) {
            const sc = score(sec.title, "", sec.keys, cfgLabel)
            if (sc >= 0) out.push({ id: "cfg:" + sec.id, glyph: sec.glyph,
                title: sec.title, group: SettingsCatalog.categoryTitle(sec.id),
                score: sc, order: out.length })
        }
        out.sort((a, b) => a.score - b.score || a.order - b.order)
        return out
    }
    function uptimeText(sec) {
        const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60)
        if (h >= 24) return Math.floor(h / 24) + " d " + (h % 24) + " h"
        if (h > 0) return h + " h " + m + " min"
        return m + " min"
    }
    function goSearchResult(r) {
        if (!r) return
        root.tab = r.id
        navSearch.text = ""
    }
    readonly property bool isCfg: tab.startsWith("cfg:")
    function titleFor(id) {
        if (id.startsWith("cfg:")) {
            for (const sec of SettingsCatalog.sections)
                if (sec.id === id.slice(4)) return sec.title
            return I18n.tr("Configurações")
        }
        for (const t of tabs) if (t.id === id) return t.title; return id }
    function subFor(id) {
        if (id.startsWith("cfg:"))
            return I18n.tr("Configurações") + " · " + SettingsCatalog.categoryTitle(id.slice(4))
        for (const t of tabs) if (t.id === id) return t.sub; return "" }
    function normalize(name) {
        if (name.startsWith("cfg:")) {
            for (const sec of SettingsCatalog.sections)
                if (sec.id === name.slice(4)) return name
        }
        const map = { "clock": "calendar", "controlcenter": "home", "controlcenter-media": "media",
                      "settings": "cfg:tema", "settings-tab": "cfg:tema",
                      "inicio": "home", "midia": "media", "audio": "audio",
                      "tela": "cfg:tela", "display": "cfg:tela", "sistema": "system", "rede": "network",
                      "clima": "weather", "calendario": "calendar",
                      "notificacoes": "notifications", "notifications-tab": "notifications",
                      "bateria": "battery",
                      "privacidade": "privacy",
                      // Secoes fundidas: nome antigo abre a casa nova.
                      "transparencia": "cfg:paineis",
                      "animacoes": "cfg:paineis",
                      "idioma": "cfg:sistema",
                      "programacao": "cfg:terminal",
                      "binds": "cfg:atalhos" }
        if (map[name]) return map[name]
        if (tabs.some(t => t.id === name)) return name
        for (const sec of SettingsCatalog.sections)
            if (sec.id === name) return "cfg:" + name
        return "home"
    }
    function show(name) {
        // Sem contentFade aqui: abrir ja anima a superficie, e trocar
        // de aba com o painel aberto dispara onTabChanged. Reiniciar
        // nos dois lugares zerava a opacidade duas vezes (flash).
        tab = normalize(name)
        if (isCfg) settingsLoaded = true
        open = true; refresh()
        if (isCfg && settingsLoader.item) settingsLoader.item.refreshInfo()
    }
    function toggle(name) {
        const target = normalize(name)
        if (open && tab === target && !compact) { open = false; return }
        compact = false
        show(target)
    }
    function toggleModule(name) {
        const target = normalize(name)
        if (open && tab === target && compact) { open = false; return }
        compact = true
        show(target)
    }
    function close() { open = false }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var player: PlayerService.player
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
    onBtListChanged: if (open && tab === "bluetooth" && btList !== "") btInfoProc.running = true
    property string batSelected: ""
    property var clipItemsData: []   // scripts/clipboard.py list (JSON)
    // Funcoes dos menus (scripts/menus.py): estado real, sem polling
    // pesado -- cada coletor nasce ao abrir a aba e morre ao sair.
    property var audioDevs: null; property var netDetails: null
    property var netSaved: []; property var btInfo: ({})
    property string btSelected: ""; property string confirmAction: ""
    property var weatherFc: null; property var batDetails: null
    property var privacyData: null; property var reminders: []
    property string clipQuery: ""
    property string notifQuery: ""; property string calSelected: ""
    property int nightTemp: 3500; property string menusError: ""
    function menusDone(kind, text) {
        let d = null
        try { d = JSON.parse(text) } catch (e) { return }
        if (kind === "audio") audioDevs = d
        else if (kind === "net") netDetails = d
        else if (kind === "saved") netSaved = d.saved || []
        else if (kind === "bt") btInfo = d.devices || ({})
        else if (kind === "weather") weatherFc = d
        else if (kind === "battery") batDetails = d
        else if (kind === "privacy") privacyData = d
        else if (kind === "reminders") reminders = d.reminders || []
        else if (kind === "clipboard") clipItemsData = d.items || []
        else if (kind === "action") {
            menusError = d.ok ? "" : (d.error ? I18n.trError(d.error) : I18n.tr("Não consegui concluir a ação."))
            refreshTimer.restart()
        }
    }
    function btInfoFor(mac) { return btInfo[mac] || null }
    function clipFiltered() {
        const q = normSearch(clipQuery)
        return clipItemsData.filter(i => q === ""
            || normSearch(i.preview + " " + i.kind).includes(q))
    }
    function clipPinsList() { return clipFiltered().filter(i => i.pinned) }
    function clipHistoryList() { return clipFiltered().filter(i => !i.pinned) }
    function clipGlyph(kind) {
        return ({ link: "\uf0c1", email: "\uf0e0", path: "\uf07b",
                  code: "\uf121", image: "\uf03e" })[kind] || "\uf0ea"
    }
    function clipKindLabel(kind) {
        return ({ link: "Link", email: I18n.tr("E-mail"),
                  path: I18n.tr("Caminho"), code: I18n.tr("Código") })[kind]
            || I18n.tr("Texto")
    }
    function clipWhen(ts) {
        const diff = Math.max(0, Math.floor(Date.now() / 1000) - ts)
        if (diff < 60) return I18n.tr("agora")
        if (diff < 3600) return I18n.tr("há %1 min").replace("%1", Math.floor(diff / 60))
        if (diff < 86400) return I18n.tr("há %1 h").replace("%1", Math.floor(diff / 3600))
        if (diff < 172800) return I18n.tr("ontem")
        return I18n.tr("há %1 d").replace("%1", Math.floor(diff / 86400))
    }
    function clipMeta(i) {
        let meta = clipWhen(i.ts) + " · " + clipKindLabel(i.kind)
        if (i.lines > 1) meta += " · " + i.lines + " " + I18n.tr("linhas")
        else if (i.bytes >= 1024) meta += " · " + Math.round(i.bytes / 102.4) / 10 + " KiB"
        if (i.masked) meta += " · " + I18n.tr("Oculto por privacidade")
        return meta
    }
    function clipAct(args) {
        clipActionProc.command = ["python3",
            Quickshell.shellDir + "/scripts/clipboard.py"].concat(args)
        clipActionProc.running = true
    }
    function notifItems() {
        const q = normSearch(notifQuery)
        return notifHistory.filter(n => q === ""
            || normSearch((n.app || "") + " " + (n.summary || "") + " " + (n.body || "")).includes(q))
    }
    function notifGroups() {
        const counts = {}
        for (const n of notifHistory) counts[n.app || I18n.tr("App")] = (counts[n.app || I18n.tr("App")] || 0) + 1
        return Object.keys(counts).sort().map(k => k + " (" + counts[k] + ")").join(" · ")
    }
    function notifGroupList() {
        const counts = {}
        for (const n of notifHistory) {
            const app = n.app || I18n.tr("App")
            counts[app] = (counts[app] || 0) + 1
        }
        return Object.keys(counts).sort()
            .map(k => ({ app: k, count: counts[k] }))
    }
    function calSelectedDate() {
        if (calSelected !== "") return calSelected
        const n = new Date()
        return n.getFullYear() + "-" + String(n.getMonth() + 1).padStart(2, "0")
            + "-" + String(n.getDate()).padStart(2, "0")
    }
    function dayReminders() {
        return reminders.filter(r => r.date === calSelectedDate())
    }
    // Telemetria ao vivo (scripts/telemetry.py stream, 1 linha JSON/s,
    // so com a aba Sistema aberta). O historico de 60s dos graficos
    // NAO mora aqui: vem continuo do BarStats (coleta leve sempre
    // ligada), entao o grafico abre ja cheio com o passado.
    property var tele: null
    property string weatherData: ""; property int brightness: -2; property bool night: false
    property int calOffset: 0
    function refresh() {
        // So o que a aba mostra: antes toda troca de aba spawnava
        // nmcli + bluetoothctl + brightnessctl + pgrep, mesmo
        // abrindo o Calendario. Painel fechado nao coleta nada
        // (timer de pos-acao e fim de conexao Wi-Fi podem chamar
        // refresh() depois do fechamento).
        if (!open) return
        if (tab === "home" || tab === "network") wifiStateProc.running = true
        if (tab === "home" || tab === "bluetooth") btStateProc.running = true
        if (tab === "home") { briProc.running = true; nightProc.running = true }
        if (tab === "network") wifiScan(false)
        if (tab === "bluetooth") btProc.running = true
        // Coletores menus.py da aba aberta (MenusProc abaixo):
        // sem isto as abas abriam vazias ou com dado velho, porque
        // ninguem ligava os processos -- so botoes manuais de
        // atualizar em Clima/Bateria/Privacidade disparavam alguns.
        // btInfo ja nasce de onBtListChanged, apos o btProc acima.
        if (tab === "audio") audioDevProc.running = true
        if (tab === "network") { netDetailsProc.running = true; netSavedProc.running = true }
        if (tab === "battery") batDetailsProc.running = true
        if (tab === "privacy") privacyProc.running = true
        if (tab === "calendar") remindersProc.running = true
        if (tab === "clipboard") {
            // Watcher com filtro de segredo; ensure e idempotente.
            Quickshell.execDetached(["python3",
                Quickshell.shellDir + "/scripts/clipboard.py", "ensure-watcher"])
            clipProc.running = true
        }
        // Clima: aba Clima e card "Agora" da home reusam a MESMA
        // busca, uma vez, e so com cidade definida (sem cidade,
        // sem linha de clima e sem requisicao). A previsao
        // (weatherFc, so a aba Clima mostra) segue a mesma regra:
        // sem cidade, menus.py consultaria o wttr.in sem cidade e
        // geolocalizaria por IP, fingindo escolha do usuario.
        if ((tab === "weather" || tab === "home")
                && Config.weatherCity.trim() !== ""
                && (weatherData === "" || weatherData === "erro"))
            weatherProc.running = true
        if (tab === "weather" && Config.weatherCity.trim() !== "")
            weatherFcProc.running = true
    }
    onTabChanged: {
        const ids = tabs.map(t => t.id)
        for (const sec of SettingsCatalog.sections) ids.push("cfg:" + sec.id)
        tabDir = ids.indexOf(tab) >= ids.indexOf(prevTab) ? 1 : -1
        prevTab = tab
        if (open) { if (isCfg) settingsLoaded = true
            refresh(); contentFade.restart() }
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
                root.tele = JSON.parse(data)
                // Historico nao entra aqui: quem alimenta os
                // graficos e o BarStats, continuo em segundo plano.
                // Empurrar tambem daqui duplicaria amostra.
            } catch (e) {}
        } } }
    MenusProc { id: clipProc; kind: "clipboard"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/clipboard.py", "list"] }
    MenusProc { id: clipActionProc; kind: "action"; onDone: (k, t) => root.menusDone(k, t)
        command: ["true"] }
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
    MenusProc { id: audioDevProc; kind: "audio"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "audio-devices"] }
    MenusProc { id: netDetailsProc; kind: "net"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "network-details"] }
    MenusProc { id: netSavedProc; kind: "saved"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "network-saved"] }
    MenusProc { id: btInfoProc; kind: "bt"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "bluetooth-info"]
            .concat(root.btDevices().map(d => d.mac)) }
    MenusProc { id: weatherFcProc; kind: "weather"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "weather",
                  Config.weatherCity.trim(), root.weatherLang] }
    MenusProc { id: batDetailsProc; kind: "battery"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "battery-details"] }
    MenusProc { id: privacyProc; kind: "privacy"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "privacy"] }
    MenusProc { id: remindersProc; kind: "reminders"; onDone: (k, t) => root.menusDone(k, t)
        command: ["python3", Quickshell.shellDir + "/scripts/menus.py", "reminders", "list"] }
    MenusProc { id: menusActionProc; kind: "action"; onDone: (k, t) => root.menusDone(k, t); command: ["true"]
        function act(args) {
            command = ["python3", Quickshell.shellDir + "/scripts/menus.py"].concat(args)
            running = true
        } }
    Timer { interval: 1000; running: root.open && root.tab === "media"; repeat: true
        onTriggered: if (root.player) root.player.positionChanged() }

    // ================= componentes =================
    // Linha de lista densa: icone, titulo, subtitulo, trailing (check/chevron/sinal)
    // Linha com switch (liga/desliga) — clique em qualquer lugar alterna
    // Tile de acesso rapido (grade do Inicio)
    component Toggle: Rectangle {
        property string glyph: ""; property string title: ""; property string state: ""
        property bool on: false
        property bool nav: false   // navegacao (Midia): chevron, sem switch
        signal tapped()
        Layout.fillWidth: true; height: 88; radius: Design.radiusLg
        color: on ? root.activeBgStrong : hover.hovered ? root.cardHover : root.cardBg
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.cardPressScale : hover.hovered ? Motion.cardHoverScale : 1
        Behavior on scale { NumberAnimation { duration: ma.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        RowLayout { anchors.fill: parent; anchors.margins: Design.space12; spacing: Design.space8
            SiriusIconBadge { glyph: parent.parent.glyph; size: 38; active: parent.parent.on }
            ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                Label { text: parent.parent.parent.title; font.pixelSize: Design.textBodyLg
                    font.weight: Design.weightStrong; color: root.ink
                    elide: Text.ElideRight; Layout.fillWidth: true }
                Label { text: parent.parent.parent.state; font.pixelSize: Design.textSmall
                    color: parent.parent.parent.on ? Theme.primary : root.muted
                    elide: Text.ElideRight; Layout.fillWidth: true }
            }
            // Switch pill 40x22: ligado/desligado legivel sem depender
            // so da cor do fundo (distinguivel em escala de cinza).
            Rectangle { visible: !parent.parent.nav
                width: 40; height: 22; radius: Design.radiusPill
                color: parent.parent.on ? Theme.primary : Design.trackBg
                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                Rectangle { width: 16; height: 16; radius: Design.radiusPill
                    anchors.verticalCenter: parent.verticalCenter
                    x: 3
                    transform: Translate { x: parent.parent.parent.on ? 18 : 0
                        Behavior on x { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
                    color: parent.parent.parent.on ? Theme.onPrimaryColor : root.ink
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } } }
            Icon { visible: parent.parent.nav; glyph: "\uf054"
                font.pixelSize: Design.textCaption; color: root.faint }
        }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }
    // Slider arrastavel: icone, nome + valor, trilho grosso com thumb
    component TransportBtn: Rectangle {
        property string glyph: ""; property bool primary: false; property bool active: false
        signal tapped()
        width: primary ? 58 : 44; height: primary ? 58 : 44; radius: primary ? 19 : 14
        color: primary ? root.ink : active ? root.activeBgStrong
             : hover.hovered ? root.cardHover : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.pressScale : hover.hovered ? Motion.hoverScale : 1
        Behavior on scale { NumberAnimation { duration: ma.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        Icon { anchors.centerIn: parent; glyph: parent.glyph
            color: parent.primary ? Theme.onPrimaryColor : parent.active ? Theme.primary : Design.ink
            font.pixelSize: parent.primary ? 20 : 15 }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }
    component StatTile: Rectangle {
        id: tile
        property string glyph: ""; property string label: ""; property string value: ""
        property real pct: -1
        Layout.fillWidth: true; height: 96; radius: Design.radiusLg; color: root.cardBg
        ColumnLayout { anchors.fill: parent; anchors.margins: Design.space14; spacing: Design.space4
            RowLayout { spacing: Design.space7
                Icon { glyph: tile.glyph; font.pixelSize: Design.textSmall; color: root.muted }
                Label { text: tile.label; font.pixelSize: Design.textCaption
                    font.weight: Design.weightStrong; color: root.muted; font.letterSpacing: Design.letterSpacingEyebrow } }
            Label { text: tile.value; font.pixelSize: Design.textStat; tabular: true
                font.weight: Design.weightStrong; color: root.ink
                elide: Text.ElideRight; Layout.fillWidth: true }
            Item { Layout.fillHeight: true }
            Rectangle { Layout.fillWidth: true; height: 5; radius: 2.5
                color: Design.surface3; visible: tile.pct >= 0
                Rectangle { height: parent.height; radius: 2.5; color: Theme.primary
                    width: parent.width; transformOrigin: Item.Left
                    // Coleta a 1 Hz, barra a 60 fps: interpolacao
                    // LINEAR entre amostras (980 ms, sem overshoot,
                    // nunca passa do valor medido) animando so o
                    // scale. Numero segue snap, amostra real.
                    scale: Math.max(0, Math.min(1, tile.pct / 100))
                    Behavior on scale { NumberAnimation {
                        duration: Motion.style === "desligada" ? 0 : 980
                        easing.type: Easing.Linear } } } }
        }
    }
    // Grafico de historico (60s): Canvas enxuto, redesenha a 1 Hz
    // quando o historico muda. Escala fixa 0-100, sem maquiagem.
    component InfoRow: RowLayout {
        property string label: ""; property string value: ""
        Layout.fillWidth: true; spacing: Design.space12
        Label { text: parent.label; font.pixelSize: Design.textBody; color: root.muted
            Layout.preferredWidth: 130 }
        Label { text: parent.value; font.pixelSize: Design.textBody; font.weight: Design.weightLabel; tabular: true
            color: root.ink; elide: Text.ElideRight; Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight }
    }
    component IconBtn: Rectangle {
        property string glyph: ""
        signal tapped()
        width: 34; height: 34; radius: Design.radiusMd
        color: hover.hovered ? root.cardHover : root.cardBg
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: ma.pressed ? Motion.pressScale : hover.hovered ? Motion.hoverScale : 1
        Behavior on scale { NumberAnimation { duration: ma.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
        HoverHandler { id: hover }
        Icon { anchors.centerIn: parent; glyph: parent.glyph; font.pixelSize: Design.textBody; color: root.ink }
        MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped() }
    }

    MorphSurface {
        id: panel
        surfaceName: "panel"
        open: root.open; enteredOnce: root.enteredOnce
        triggerX: root.triggerX
        originX: root.anchoredX; originY: root.anchoredY
        targetWidth: root.menuW; targetHeight: root.menuH

        RowLayout {
            anchors.fill: parent; anchors.margins: Design.panelPad; spacing: Design.space20
            opacity: panel.reveal
            transform: Translate { y: (1 - panel.reveal) * Motion.itemShift }
            // NAVEGACAO unica no estilo das configuracoes completas:
            // busca + lista texto com icone, grupos Menu e Configuracoes
            ColumnLayout {
                visible: !root.compact
                Layout.preferredWidth: root.compact ? 0 : 232
                Layout.maximumWidth: root.compact ? 0 : 232
                Layout.fillHeight: true; spacing: Design.space4
                SiriusLogo { markSize: 28; text: "Sirius"; ink: root.ink }
                // Busca unificada (menu + configuracoes) no campo unico
                SiriusSearchField { id: navSearch; fieldH: 36
                    placeholder: I18n.tr("Buscar…")
                    onEdited: root.searchQuery = navSearch.text
                    onAccepted: if (root.searchResults.length > 0)
                        root.goSearchResult(root.searchResults[0]) }
                Item { Layout.fillWidth: true; Layout.fillHeight: true
                Flickable { id: navFlick; anchors.fill: parent; anchors.rightMargin: Design.space8; clip: true
                    contentHeight: navCol.implicitHeight; boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout { id: navCol; width: parent.width; spacing: 0
                        Label { visible: root.searchQuery.trim() !== ""
                            text: I18n.tr("RESULTADOS")
                            font.pixelSize: Design.textMicro; font.weight: Design.weightStrong
                            color: root.faint; font.letterSpacing: Design.letterSpacingEyebrow; Layout.topMargin: Design.space6; Layout.bottomMargin: Design.space2 }
                        // Resultados da busca unificada: lista unica,
                        // grupo como rotulo discreto a direita.
                        Repeater { model: root.searchQuery.trim() !== "" ? root.searchResults : []
                            Rectangle { required property var modelData
                                required property int index
                                Layout.fillWidth: true; height: 36; radius: Design.radiusMd
                                readonly property bool active: root.tab === modelData.id
                                color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24)
                                     : resHover.hovered ? Design.surface2 : "transparent"
                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                scale: resMa.pressed ? Motion.rowPressScale : 1
                                Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                HoverHandler { id: resHover }
                                RowLayout { anchors.fill: parent; anchors.leftMargin: Design.space12; anchors.rightMargin: Design.space10; spacing: Design.space10
                                    Icon { glyph: modelData.glyph; font.pixelSize: Design.textBodyLg; color: active ? Theme.primary : root.muted }
                                    Label { text: modelData.title; font.pixelSize: Design.textBody; font.weight: active ? Design.weightLabel : Design.weightBody; color: active ? root.ink : root.muted; Layout.fillWidth: true; elide: Text.ElideRight }
                                    Label { text: modelData.group; font.pixelSize: Design.textMicro; color: root.faint } }
                                activeFocusOnTab: true
                                border.width: activeFocus ? 2 : 0
                                border.color: Design.focusRing
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.title
                                Keys.onReturnPressed: root.goSearchResult(modelData)
                                Keys.onSpacePressed: root.goSearchResult(modelData)
                                MouseArea { id: resMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.goSearchResult(modelData) } } }
                        ColumnLayout { visible: root.searchQuery.trim() !== "" && root.searchResults.length === 0
                            Layout.fillWidth: true; Layout.topMargin: Design.space18; spacing: Design.space6
                            Icon { glyph: "\uf002"; font.pixelSize: Design.textHeadingSm; color: root.faint
                                Layout.alignment: Qt.AlignHCenter }
                            Label { text: I18n.tr("Nada encontrado"); font.pixelSize: Design.textBody
                                font.weight: Design.weightLabel; color: root.muted
                                Layout.alignment: Qt.AlignHCenter }
                            Label { text: I18n.tr("Tenta outro termo."); font.pixelSize: Design.textSmall
                                color: root.faint; Layout.alignment: Qt.AlignHCenter } }
                        Label { visible: root.searchQuery.trim() === ""
                            text: I18n.tr("Monitoramento").toUpperCase()
                            font.pixelSize: Design.textMicro; font.weight: Design.weightStrong
                            color: root.faint; font.letterSpacing: Design.letterSpacingEyebrow
                            Layout.leftMargin: Design.space8
                            Layout.topMargin: Design.space6; Layout.bottomMargin: Design.space2 }
                        Repeater { model: root.searchQuery.trim() === "" ? root.tabs : []
                            Rectangle { id: navItem; required property var modelData
                                property var panelRoot: root
                                onActiveChanged: if (active) Qt.callLater(() => navItem.panelRoot.scrollNavTo(navItem))
                                Connections { target: root
                                    function onOpenChanged() { if (root.open && navItem.active) Qt.callLater(() => navItem.panelRoot.scrollNavTo(navItem)) } }
                                required property int index
                                Layout.fillWidth: true; height: 36; radius: Design.radiusMd
                                readonly property bool active: root.tab === modelData.id
                                color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24)
                                     : navHover.hovered ? Design.surface2 : "transparent"
                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                scale: navMa.pressed ? Motion.rowPressScale : 1
                                Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                // Stagger com teto curto (5): o ultimo item
                                // nao espera 10*stagger invisivel; comeca
                                // legivel (0.35) e assenta. Item fora da
                                // dobra nao precisa de coreografia.
                                opacity: root.open ? 1 : 0.35
                                transform: Translate { x: root.open ? 0 : -Motion.itemShift
                                    Behavior on x { SequentialAnimation {
                                        PauseAnimation { duration: root.open ? Math.min(index, 5) * Motion.stagger : 0 }
                                        NumberAnimation { duration: Motion.itemShift !== 0 ? (root.open ? Motion.content : Motion.exit) : 0
                                            easing.type: root.open ? Motion.easeSettle : Motion.easeExit } } } }
                                Behavior on opacity { SequentialAnimation {
                                    PauseAnimation { duration: root.open ? Math.min(index, 5) * Motion.stagger : 0 }
                                    NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                        easing.type: root.open ? Motion.easeOut : Motion.easeExit } } }
                                HoverHandler { id: navHover }
                                RowLayout { anchors.fill: parent; anchors.leftMargin: Design.space8; anchors.rightMargin: Design.space8; spacing: Design.space10
                                    Rectangle { width: 30; height: 30; radius: Design.radiusSm
                                        color: active ? Theme.primary : Design.surface2
                                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                        Icon { anchors.centerIn: parent; glyph: modelData.glyph; font.pixelSize: Design.textBody; color: active ? Theme.onPrimaryColor : root.muted } }
                                    Label { text: modelData.title; font.pixelSize: Design.textBody; font.weight: active ? Design.weightLabel : Design.weightBody; color: active ? root.ink : root.muted; Layout.fillWidth: true; elide: Text.ElideRight } }
                                activeFocusOnTab: true
                                border.width: activeFocus ? 2 : 0
                                border.color: Design.focusRing
                                Accessible.role: Accessible.PageTab
                                Accessible.name: modelData.title
                                Accessible.selected: active
                                Keys.onReturnPressed: { root.tab = modelData.id; navSearch.text = "" }
                                Keys.onSpacePressed: { root.tab = modelData.id; navSearch.text = "" }
                                MouseArea { id: navMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.tab = modelData.id; navSearch.text = "" } } } }
                        Repeater { model: root.searchQuery.trim() === "" ? SettingsCatalog.categories : []
                            ColumnLayout { required property var modelData
                                readonly property var catData: modelData
                                Layout.fillWidth: true; spacing: Design.space2
                                Label { text: catData.title.toUpperCase()
                                    font.pixelSize: Design.textMicro
                                    font.weight: Design.weightLabel
                                    color: root.faint
                                    Layout.leftMargin: Design.space8
                                    Layout.topMargin: Design.space10
                                    Layout.bottomMargin: Design.space2 }
        Repeater { model: SettingsCatalog.sectionsIn(catData.id)
                                    Rectangle { id: cfgItem; required property var modelData
                                        property var panelRoot: root
                                        onActiveChanged: if (active) Qt.callLater(() => cfgItem.panelRoot.scrollNavTo(cfgItem))
                                        Connections { target: root
                                            function onOpenChanged() { if (root.open && cfgItem.active) Qt.callLater(() => cfgItem.panelRoot.scrollNavTo(cfgItem)) } }
                                        required property int index
                                        Layout.fillWidth: true; height: 36; radius: Design.radiusMd
                                        visible: true
                                        readonly property bool active: root.tab === "cfg:" + modelData.id
                                        color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24)
                                             : cfgHover.hovered ? Design.surface2 : "transparent"
                                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                        scale: cfgMa.pressed ? Motion.rowPressScale : 1
                                        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                        opacity: root.open ? 1 : 0.35
                                        transform: Translate { x: root.open ? 0 : -Motion.itemShift
                                            Behavior on x { SequentialAnimation {
                                                PauseAnimation { duration: root.open ? Math.min(index, 5) * Motion.stagger : 0 }
                                                NumberAnimation { duration: Motion.itemShift !== 0 ? (root.open ? Motion.content : Motion.exit) : 0
                                                    easing.type: root.open ? Motion.easeSettle : Motion.easeExit } } } }
                                        Behavior on opacity { SequentialAnimation {
                                            PauseAnimation { duration: root.open ? Math.min(index, 5) * Motion.stagger : 0 }
                                            NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                                easing.type: root.open ? Motion.easeOut : Motion.easeExit } } }
                                        HoverHandler { id: cfgHover }
                                        RowLayout { anchors.fill: parent; anchors.leftMargin: Design.space8; anchors.rightMargin: Design.space8; spacing: Design.space10
                                            Rectangle { width: 30; height: 30; radius: Design.radiusSm
                                                color: active ? Theme.primary : Design.surface2
                                                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                                Icon { anchors.centerIn: parent; glyph: modelData.glyph; font.pixelSize: Design.textBody; color: active ? Theme.onPrimaryColor : root.muted } }
                                            Label { text: modelData.title; font.pixelSize: Design.textBody; font.weight: active ? Design.weightLabel : Design.weightBody; color: active ? root.ink : root.muted; Layout.fillWidth: true; elide: Text.ElideRight } }
                                        activeFocusOnTab: true
                                        border.width: activeFocus ? 2 : 0
                                        border.color: Design.focusRing
                                        Accessible.role: Accessible.PageTab
                                        Accessible.name: modelData.title
                                        Accessible.selected: active
                                        Keys.onReturnPressed: { root.tab = "cfg:" + modelData.id; navSearch.text = "" }
                                        Keys.onSpacePressed: { root.tab = "cfg:" + modelData.id; navSearch.text = "" }
                                        MouseArea { id: cfgMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: { root.tab = "cfg:" + modelData.id; navSearch.text = "" } } } }
                            } }
                    } }
                // Lista unica longa (Menu + Configuracoes):
                // scrollbar sempre que o conteudo passa da altura.
                SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
                    anchors.bottom: parent.bottom; target: navFlick
                    visible: navFlick.contentHeight > navFlick.height }
                }
            }
            Rectangle { visible: !root.compact
                Layout.fillHeight: true; width: 1; color: Design.hairline }
            // CONTEUDO
            ColumnLayout {
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: Design.space14
                RowLayout { Layout.fillWidth: true; spacing: Design.space12
                    ColumnLayout { id: headerCol; spacing: Design.space1
                        transform: Translate { id: headerShift }
                        Label { text: root.titleFor(root.tab); font.pixelSize: Design.textStat
                            font.weight: Design.weightStrong; color: root.ink }
                        Label { text: root.subFor(root.tab); font.pixelSize: Design.textSmall; color: root.muted } }
                    Item { Layout.fillWidth: true }
                    IconBtn { visible: root.compact; glyph: "\uf065"
                        onTapped: root.compact = false }
                    IconBtn { glyph: "\uf00d"; onTapped: root.close() }
                }
                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Flickable {
                        id: flick
                        visible: !root.isCfg
                        anchors.fill: parent; anchors.rightMargin: Design.space10
                        contentHeight: content.implicitHeight; clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        opacity: 1
                        transform: Translate { id: contentShift }
                        // Troca de aba legivel na hora: parte de 0.6 (nunca
                        // de 0) e assenta em Motion.fast. Clicar rapido
                        // entre abas nao apaga o conteudo a cada clique, e
                        // a superficie oculta (menu x configuracoes) nao
                        // anima atras da visivel.
                        ParallelAnimation { id: contentFade
                            NumberAnimation { target: flick; property: "opacity"
                                from: Motion.tabFadeFrom; to: 1; duration: root.isCfg ? 0 : Motion.fast; easing.type: Motion.easeOut }
                            NumberAnimation { target: contentShift; property: "y"
                                from: Motion.tabShift * root.tabDir; to: 0
                                duration: root.isCfg ? 0 : Motion.fast; easing.type: Motion.easeSettle }
                            NumberAnimation { target: settingsLoader; property: "opacity"
                                from: Motion.tabFadeFrom; to: 1; duration: root.isCfg ? Motion.fast : 0; easing.type: Motion.easeOut }
                            NumberAnimation { target: settingsShift; property: "y"
                                from: Motion.tabShift * root.tabDir; to: 0
                                duration: root.isCfg ? Motion.fast : 0; easing.type: Motion.easeSettle }
                            NumberAnimation { target: headerCol; property: "opacity"
                                from: Motion.tabFadeFrom; to: 1; duration: Motion.fast; easing.type: Motion.easeOut }
                            NumberAnimation { target: headerShift; property: "y"
                                from: Motion.itemShift * root.tabDir; to: 0
                                duration: Motion.fast; easing.type: Motion.easeSettle } }
                        // Aba nova comeca no topo (sem herdar o scroll da
                        // anterior, que abria a aba no meio/vazia).
                        Connections { target: root
                            function onTabChanged() { flick.contentY = 0 } }
                        ColumnLayout {
                            id: content
                            width: flick.width; spacing: Design.space14

                            // INICIO (L2 bento): toggles horizontais,
                            // Som e tela + card Agora lado a lado,
                            // fileira de atalhos. Sem eyebrows e sem
                            // telemetria (stream so na aba Sistema).
                            // INICIO Retrato: trilho de identidade a
                            // esquerda, maquina trabalhando a direita.
                            // Tela estreita empilha o trilho no topo.
                            GridLayout { visible: root.tab === "home"
                                columns: root.menuW < 860 ? 1 : 2
                                columnSpacing: Design.space14
                                rowSpacing: Design.space14
                                Layout.fillWidth: true
                                SiriusCard {
                                    Layout.preferredWidth: root.menuW < 860 ? -1 : 288
                                    Layout.fillWidth: root.menuW < 860
                                    Layout.alignment: Qt.AlignTop
                                    // Fundo do perfil limpo: sem logo
                                    // grande nem foto atras. Quem muda
                                    // e o avatar, no seletor abaixo.
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 150
                                        radius: Design.radiusLg
                                        clip: true
                                        color: Design.surface1
                                        ColumnLayout {
                                            anchors.centerIn: parent
                                            spacing: Design.space6
                                            ProfileAvatar {
                                                size: root.menuW < 860 ? 80 : 80
                                                Layout.alignment: Qt.AlignHCenter }
                                            Label { text: Profile.displayName
                                                font.pixelSize: Design.textHeadingSm
                                                font.weight: Design.weightStrong
                                                color: root.ink
                                                elide: Text.ElideRight
                                                Layout.alignment: Qt.AlignHCenter
                                                Layout.maximumWidth: 248 }
                                            Label { text: Profile.machineLine
                                                visible: text !== ""
                                                font.pixelSize: Design.textSmall
                                                color: root.muted
                                                elide: Text.ElideRight
                                                Layout.alignment: Qt.AlignHCenter
                                                Layout.maximumWidth: 248 }
                                            Label { visible: Profile.uptime > 0
                                                text: I18n.tr("ligado há %1").arg(root.uptimeText(Profile.uptime))
                                                font.pixelSize: Design.textCaption
                                                color: root.faint
                                                Layout.alignment: Qt.AlignHCenter } }
                                    }
                                    DistroLogoPicker { compact: true }
                                    ProfileAvatarPicker { compact: true }
                                    Flow { Layout.fillWidth: true; spacing: Design.space8
                                            SiriusChip { text: I18n.tr("Bloquear")
                                                onTapped: { root.open = false; Quickshell.execDetached(["qs", "-c", "sirius-shell", "ipc", "call", "sirius-lock", "lock"]) } }
                                            SiriusChip { text: I18n.tr("Energia")
                                                onTapped: { root.open = false; Quickshell.execDetached(["qs", "-c", "sirius-shell", "ipc", "call", "sirius", "powermenu"]) } }
                                            SiriusChip { text: I18n.tr("Configurações")
                                                onTapped: root.tab = "cfg:perfil" } }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: Design.space12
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
                                            if (root.night) Quickshell.execDetached(["hyprsunset", "-t", String(root.nightTemp)])
                                            else Quickshell.execDetached(["pkill", "-x", "hyprsunset"]) } }
                                    Toggle { glyph: "\uf1f6"; title: I18n.tr("Não perturbe"); on: Config.dnd
                                        state: on ? I18n.tr("Ligado") : I18n.tr("Desligado")
                                        onTapped: Config.set("dnd", !Config.dnd) }
                                    Toggle { glyph: "\uf028"; title: I18n.tr("Mudo"); on: !!(root.sink && root.sink.audio && root.sink.audio.muted)
                                        state: on ? I18n.tr("Silenciado") : I18n.tr("Som ativo")
                                        onTapped: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted }
                                    Toggle { glyph: "\uf001"; title: I18n.tr("Mídia"); nav: true
                                        on: !!(root.player && root.player.isPlaying)
                                        state: root.player ? (root.player.trackTitle || I18n.tr("Pausado")) : I18n.tr("Nada tocando")
                                        onTapped: root.tab = "media" }
                                }
                                RowLayout { Layout.fillWidth: true; spacing: Design.space12
                                        Layout.minimumHeight: 190
                                        Layout.fillHeight: true
                                    SiriusCard {
                                        Layout.preferredWidth: 360; Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Item { Layout.fillHeight: true }
                                        SiriusSliderRow { glyph: "\uf028"; name: I18n.tr("Volume"); Layout.fillWidth: true
                                            value: root.sink && root.sink.audio ? root.sink.audio.volume : 0
                                            onMoved: v => { if (root.sink && root.sink.audio) root.sink.audio.volume = v } }
                                        SiriusSliderRow { glyph: ""; name: I18n.tr("Volume do microfone"); Layout.fillWidth: true
                                            value: root.source && root.source.audio ? root.source.audio.volume : 0
                                            onMoved: v => { if (root.source && root.source.audio) root.source.audio.volume = v } }
                                        Item { Layout.fillHeight: true }
                                        SiriusDivider { visible: root.brightness >= 0 }
                                        SiriusSliderRow { glyph: "\uf185"; name: I18n.tr("Brilho"); Layout.fillWidth: true
                                            visible: root.brightness >= 0
                                            value: root.brightness >= 0 ? root.brightness / 100 : 0
                                            onMoved: v => { root.brightness = Math.round(v * 100)
                                                Quickshell.execDetached(["brightnessctl", "-c", "backlight", "set", Math.round(v * 100) + "%"]) } }
                                        Label { visible: root.brightness === -1
                                            text: I18n.tr("Brilho indisponível neste monitor")
                                            font.pixelSize: Design.textCaption; color: root.muted; Layout.fillWidth: true }
                                    }
                                    // Card "Agora": relogio/data reais;
                                    // clima so com cidade definida E dado
                                    // real da mesma busca da aba Clima.
                                    Rectangle {
                                        Layout.preferredWidth: 232; Layout.fillHeight: true
                                        implicitHeight: 148
                                        radius: Design.radiusLg
                                        color: agoraHover.hovered ? root.cardHover : root.cardBg
                                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                        scale: agoraMa.pressed ? Motion.cardPressScale : agoraHover.hovered ? Motion.cardHoverScale : 1
                                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                        HoverHandler { id: agoraHover }
                                        ColumnLayout { anchors.fill: parent; anchors.margins: Design.space16; spacing: Design.space2
                                            Item { Layout.fillHeight: true }
                                            Label { text: I18n.tr("Agora").toUpperCase()
                                                font.pixelSize: Design.textMicro; font.weight: Design.weightStrong
                                                color: root.faint; font.letterSpacing: Design.letterSpacingEyebrow }
                                            Label { text: I18n.timeString(root.nowDate)
                                                font.pixelSize: Design.textDisplayMd; font.weight: Design.weightStrong
                                                tabular: true; color: root.ink }
                                            Label { text: I18n.dateString(root.nowDate, "dddd, d MMMM")
                                                font.pixelSize: Design.textSmall; color: root.muted
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Item { Layout.fillHeight: true }
                                            RowLayout { spacing: Design.space6
                                                visible: Config.weatherCity.trim() !== ""
                                                    && root.weatherData !== "" && root.weatherData !== "erro"
                                                Icon { glyph: "\uf0c2"; font.pixelSize: Design.textSmall; color: Theme.primary }
                                                Label { text: root.weatherTemp() + " · " + root.weatherCond()
                                                    font.pixelSize: Design.textSmall; color: root.muted
                                                    elide: Text.ElideRight; Layout.fillWidth: true } }
                                        }
                                        MouseArea { id: agoraMa; anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.tab = Config.weatherCity.trim() !== "" ? "weather" : "calendar" }
                                    }
                                }
                                RowLayout { Layout.fillWidth: true; spacing: Design.space12
                                    SiriusShortcutTile { glyph: "\uf013"; title: I18n.tr("Configurações")
                                        subtitle: I18n.tr("Aparência")
                                        onTapped: root.tab = "cfg:tema" }
                                    SiriusShortcutTile { glyph: "\uf001"; title: I18n.tr("Mídia")
                                        subtitle: root.player ? (root.player.trackTitle || I18n.tr("Pausado")) : I18n.tr("Nada tocando")
                                        onTapped: root.tab = "media" }
                                    SiriusShortcutTile { glyph: "\uf21e"; title: I18n.tr("Telemetria")
                                        subtitle: I18n.tr("Uso de recursos")
                                        onTapped: root.tab = "system" }
                                }
                                }
                            }
                            // MIDIA
                            ColumnLayout { visible: root.tab === "media"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusCard { pad: 18
                                    RowLayout { spacing: Design.space18; Layout.fillWidth: true
                                        Rectangle { width: 128; height: 128; radius: Design.radiusLg
                                            color: root.insetBg; clip: true
                                            Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                                                source: root.player ? (root.player.trackArtUrl || "") : ""
                                                visible: source !== "" }
                                            Icon { anchors.centerIn: parent; glyph: "\uf001"
                                                font.pixelSize: Design.iconDisplay; color: root.faint
                                                visible: !root.player || !root.player.trackArtUrl } }
                                        ColumnLayout { Layout.fillWidth: true; spacing: Design.space5
                                            Rectangle { radius: Design.radiusXs; color: root.activeBg
                                                implicitWidth: appLabel.implicitWidth + 16; implicitHeight: 22
                                                visible: !!(root.player && root.player.identity)
                                                Label { id: appLabel; anchors.centerIn: parent
                                                    text: root.player ? (root.player.identity || "") : ""
                                                    font.pixelSize: Design.textCaption; font.weight: Design.weightStrong
                                                    color: Theme.primary } }
                                            Label { text: root.player ? (root.player.trackTitle || I18n.tr("Nada reproduzindo")) : I18n.tr("Nada reproduzindo")
                                                font.pixelSize: Design.textHeading; font.weight: Design.weightStrong; color: root.ink
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Label { text: root.player ? (root.player.trackArtist || "") : I18n.tr("Iniciar reprodução em um app MPRIS")
                                                font.pixelSize: Design.textBody; color: root.muted
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Label { text: root.player ? (root.player.trackAlbum || "") : ""
                                                visible: text !== ""; font.pixelSize: Design.textSmall; color: root.faint
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Item { Layout.fillHeight: true }
                                            Label { font.pixelSize: Design.textSmall; color: root.muted
                                                text: root.player && root.player.isPlaying ? I18n.tr("Tocando agora") : I18n.tr("Pausado") }
                                        }
                                    }
                                    // Resumo: progresso sem seek e so
                                    // tocar/pausar. Transporte completo,
                                    // letra, fila e volumes vivem no
                                    // Sirius Player e na aba Audio.
                                    ColumnLayout { spacing: Design.space4; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 7; radius: 3.5
                                            color: Design.surface3
                                            Rectangle { height: parent.height; radius: 3.5; color: Theme.primary
                                                width: parent.width; transformOrigin: Item.Left
                                                scale: root.player && root.player.length > 0
                                                    ? Math.min(1, root.player.position / root.player.length) : 0 } }
                                        RowLayout { Layout.fillWidth: true
                                            Label { text: root.fmtTime(root.player ? root.player.position : 0)
                                                font.pixelSize: Design.textCaption; color: root.muted }
                                            Item { Layout.fillWidth: true }
                                            Label { text: root.fmtTime(root.player ? root.player.length : 0)
                                                font.pixelSize: Design.textCaption; color: root.muted } }
                                    }
                                    RowLayout { Layout.alignment: Qt.AlignHCenter; spacing: Design.space10
                                        TransportBtn { primary: true
                                            glyph: root.player && root.player.isPlaying ? "\uf04c" : "\uf04b"
                                            onTapped: if (root.player) root.player.togglePlaying() }
                                    }
                                }
                                SiriusCard {
                                    SiriusActionRow { title: I18n.tr("Abrir player")
                                        sub: I18n.tr("Transporte completo, letra e fila no Sirius Player.")
                                        onTapped: root.openPlayerRequested() }
                                }
                            }
                            // AUDIO
                            ColumnLayout { visible: root.tab === "audio"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusSectionLabel { text: I18n.tr("SAÍDA") }
                                SiriusCard {
                                    RowLayout { spacing: Design.space12; Layout.fillWidth: true
                                        SiriusIconBadge { glyph: "\uf028"
                                            active: !!(root.sink && root.sink.audio && !root.sink.audio.muted) }
                                        ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
                                            Label { text: root.sink ? (root.sink.description || root.sink.name || "") : I18n.tr("Sem dispositivo")
                                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel; color: root.ink
                                                elide: Text.ElideRight; Layout.fillWidth: true }
                                            Label { text: I18n.tr("Saída padrão"); font.pixelSize: Design.textCaption; color: root.muted } }
                                    }
                                    SiriusSliderRow { glyph: ""; name: I18n.tr("Volume"); Layout.fillWidth: true
                                        value: root.sink && root.sink.audio ? root.sink.audio.volume : 0
                                        onMoved: v => { if (root.sink && root.sink.audio) root.sink.audio.volume = v } }
                                    SiriusDivider {}
                                    SiriusSwitchRow { glyph: "\uf026"; text: I18n.tr("Mutar saída")
                                        subtitle: root.sink && root.sink.audio && root.sink.audio.muted ? I18n.tr("Som silenciado") : I18n.tr("Som ativo")
                                        on: !!(root.sink && root.sink.audio && root.sink.audio.muted)
                                        onTapped: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted }
                                }
                                SiriusSectionLabel { text: I18n.tr("DISPOSITIVOS DE SAÍDA") }
                                SiriusListCard {
                                    Repeater { model: root.audioDevs ? root.audioDevs.sinks : []
                                        SiriusRow { required property var modelData
                                            glyph: "\uf028"; text: modelData.description
                                            subtitle: modelData.default ? I18n.tr("Saída padrão") : I18n.tr("Toque pra usar esta saída")
                                            check: modelData.default; active: modelData.default
                                            onTapped: menusActionProc.act(["audio-set-default", "sink", modelData.name]) } }
                                    SiriusEmptyState { glyph: "\uf028"; text: I18n.tr("Nenhuma saída encontrada")
                                        subtitle: I18n.tr("O PipeWire não expôs dispositivos")
                                        visible: !root.audioDevs || root.audioDevs.sinks.length === 0 }
                                }
                                SiriusSectionLabel { text: I18n.tr("ENTRADA") }
                                SiriusCard {
                                    SiriusSwitchRow { glyph: "\uf130"; text: I18n.tr("Mutar microfone")
                                        subtitle: root.source ? (root.source.description || root.source.name || I18n.tr("Microfone padrão")) : I18n.tr("Sem microfone")
                                        on: !!(root.source && root.source.audio && root.source.audio.muted)
                                        onTapped: if (root.source && root.source.audio) root.source.audio.muted = !root.source.audio.muted }
                                }
                                SiriusListCard {
                                    Repeater { model: root.audioDevs ? root.audioDevs.sources : []
                                        SiriusRow { required property var modelData
                                            glyph: "\uf130"; text: modelData.description
                                            subtitle: modelData.default ? I18n.tr("Microfone padrão") : I18n.tr("Toque pra usar este microfone")
                                            check: modelData.default; active: modelData.default
                                            onTapped: menusActionProc.act(["audio-set-default", "source", modelData.name]) } }
                                }
                                SiriusCard {
                                    SiriusSliderRow { glyph: "\uf130"; name: I18n.tr("Volume do microfone"); Layout.fillWidth: true
                                        value: root.source && root.source.audio ? root.source.audio.volume : 0
                                        onMoved: v => { if (root.source && root.source.audio) root.source.audio.volume = v } }
                                }
                                SiriusSectionLabel { text: I18n.tr("APPS TOCANDO") }
                                SiriusCard {
                                    Repeater { model: Pipewire.nodes.values.filter(n => n.isStream && n.audio)
                                        SiriusSliderRow { required property var modelData; glyph: "\uf001"; Layout.fillWidth: true
                                            name: modelData.description || modelData.name || "stream"
                                            value: modelData.audio ? modelData.audio.volume : 0
                                            onMoved: v => { if (modelData.audio) modelData.audio.volume = v } } }
                                    SiriusEmptyState { glyph: "\uf001"; text: I18n.tr("Nenhum app tocando")
                                        subtitle: I18n.tr("Streams de áudio aparecem aqui")
                                        visible: Pipewire.nodes.values.filter(n => n.isStream && n.audio).length === 0 }
                                }
                                SiriusListCard { visible: Pipewire.nodes.values.filter(n => n.isStream && n.audio).length > 0
                                    Repeater { model: Pipewire.nodes.values.filter(n => n.isStream && n.audio)
                                        SiriusSwitchRow { required property var modelData
                                            glyph: "\uf026"; text: I18n.tr("Mutar") + " " + (modelData.description || modelData.name || "stream")
                                            subtitle: modelData.audio && modelData.audio.muted ? I18n.tr("Silenciado") : I18n.tr("Som ativo")
                                            on: !!(modelData.audio && modelData.audio.muted)
                                            onTapped: if (modelData.audio) modelData.audio.muted = !modelData.audio.muted } }
                                }
                            }
                            // SISTEMA: telemetria ao vivo (1 Hz, so com
                            // a aba aberta; sem botao Atualizar, o
                            // stream e o relogio)
                            ColumnLayout { visible: root.tab === "system"; spacing: Design.space14; Layout.fillWidth: true
                                RowLayout { spacing: Design.space10; Layout.fillWidth: true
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
                                SiriusSectionLabel { text: I18n.tr("HISTÓRICO (60S)") }
                                SiriusCard {
                                    RowLayout { Layout.fillWidth: true
                                        Label { text: "CPU"; font.pixelSize: Design.textCaption; font.weight: Design.weightStrong
                                            color: root.muted; Layout.fillWidth: true }
                                        Label { text: I18n.tr("Pico") + " " + root.histPeak(BarStats.cpuHist)
                                            font.pixelSize: Design.textCaption; color: root.muted } }
                                    Sparkline { values: BarStats.cpuHist }
                                    RowLayout { Layout.fillWidth: true
                                        Label { text: "RAM"; font.pixelSize: Design.textCaption; font.weight: Design.weightStrong
                                            color: root.muted; Layout.fillWidth: true }
                                        Label { text: I18n.tr("Pico") + " " + root.histPeak(BarStats.ramHist)
                                            font.pixelSize: Design.textCaption; color: root.muted } }
                                    Sparkline { values: BarStats.ramHist
                                        lineColor: Theme.secondary }
                                }
                                SiriusSectionLabel { text: I18n.tr("NÚCLEOS") }
                                SiriusCard {
                                    Label { visible: !root.tele || !root.tele.cores || root.tele.cores.length === 0
                                        text: I18n.tr("indisponível"); font.pixelSize: Design.textSmall; color: root.muted }
                                    GridLayout { columns: 2; columnSpacing: 22; rowSpacing: 7
                                        Layout.fillWidth: true
                                        visible: !!(root.tele && root.tele.cores && root.tele.cores.length > 0)
                                        // Modelo fixo por contagem: com o
                                        // array como modelo, cada amostra
                                        // recriava os delegates e matava a
                                        // interpolacao das barras.
                                        Repeater { model: root.tele && root.tele.cores ? root.tele.cores.length : 0
                                            MeterRow { required property int index
                                                readonly property var corePct: root.tele && root.tele.cores
                                                    && index < root.tele.cores.length
                                                    ? root.tele.cores[index] : null
                                                label: "CPU" + index
                                                pct: corePct === null || corePct === undefined ? -1 : corePct
                                                value: root.fmtPct(corePct) } } }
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
                                SiriusSectionLabel { text: I18n.tr("MEMÓRIA") }
                                SiriusCard {
                                    MeterRow { label: I18n.tr("Usada")
                                        pct: root.tele && root.tele.mem ? root.tele.mem.pct : -1
                                        value: root.tele && root.tele.mem
                                            ? root.fmtBytes(root.tele.mem.used) + " / " + root.fmtBytes(root.tele.mem.total) : "—" }
                                    InfoRow { label: "Cache"
                                        value: root.tele && root.tele.mem ? root.fmtBytes(root.tele.mem.cache) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: "Buffers"
                                        value: root.tele && root.tele.mem ? root.fmtBytes(root.tele.mem.buffers) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Disponível")
                                        value: root.tele && root.tele.mem ? root.fmtBytes(root.tele.mem.available) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: "Swap / zram"
                                        value: root.tele && root.tele.mem && root.tele.mem.swap_total > 0
                                            ? root.fmtBytes(root.tele.mem.swap_used) + " / " + root.fmtBytes(root.tele.mem.swap_total)
                                            : I18n.tr("indisponível") }
                                }
                                SiriusSectionLabel { text: "GPU" }
                                SiriusCard {
                                    Label { visible: !root.tele || !root.tele.gpu
                                        text: I18n.tr("indisponível")
                                        font.pixelSize: Design.textSmall; color: root.muted }
                                    ColumnLayout { visible: !!(root.tele && root.tele.gpu)
                                        Layout.fillWidth: true; spacing: Design.space12
                                        InfoRow { label: I18n.tr("Ocupação")
                                            value: root.tele && root.tele.gpu
                                                && root.tele.gpu.busy !== null
                                                && root.tele.gpu.busy !== undefined
                                                ? root.tele.gpu.busy + "%"
                                                : I18n.tr("indisponível") }
                                        SiriusDivider {}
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
                                        SiriusDivider {}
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
                                        SiriusDivider {}
                                        InfoRow { label: I18n.tr("Temperatura")
                                            value: root.tele && root.tele.gpu
                                                && root.tele.gpu.temp_c !== null
                                                && root.tele.gpu.temp_c !== undefined
                                                ? root.tele.gpu.temp_c.toFixed(1) + " °C"
                                                : I18n.tr("indisponível") }
                                    }
                                }
                                SiriusSectionLabel { text: I18n.tr("REDE") }
                                SiriusCard {
                                    InfoRow { label: I18n.tr("Interface")
                                        value: root.tele && root.tele.net ? root.tele.net.iface : I18n.tr("indisponível") }
                                    SiriusDivider {}
                                    InfoRow { label: "↓ Download"
                                        value: root.tele && root.tele.net ? root.fmtRate(root.tele.net.down_bps) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: "↑ Upload"
                                        value: root.tele && root.tele.net ? root.fmtRate(root.tele.net.up_bps) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Total recebido")
                                        value: root.tele && root.tele.net ? root.fmtBytes(root.tele.net.rx_total) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Total enviado")
                                        value: root.tele && root.tele.net ? root.fmtBytes(root.tele.net.tx_total) : "—" }
                                }
                                SiriusSectionLabel { text: I18n.tr("DISCO") }
                                SiriusCard {
                                    MeterRow { label: root.tele && root.tele.disk && root.tele.disk.device
                                            ? root.tele.disk.device : "/"
                                        pct: root.tele && root.tele.disk ? root.tele.disk.pct : -1
                                        value: root.tele && root.tele.disk
                                            ? root.fmtBytes(root.tele.disk.used) + " / " + root.fmtBytes(root.tele.disk.total) : "—" }
                                    InfoRow { label: I18n.tr("Leitura")
                                        value: root.tele && root.tele.disk ? root.fmtRate(root.tele.disk.read_bps) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Escrita")
                                        value: root.tele && root.tele.disk ? root.fmtRate(root.tele.disk.write_bps) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Livre")
                                        value: root.tele && root.tele.disk ? root.fmtBytes(root.tele.disk.free) : "—" }
                                }
                                SiriusSectionLabel { text: I18n.tr("SENSORES") }
                                SiriusCard {
                                    Label { visible: !root.tele || !root.tele.temps || root.tele.temps.length === 0
                                        text: I18n.tr("Nenhum sensor de temperatura exposto nesta máquina.")
                                        font.pixelSize: Design.textSmall; color: root.muted
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Repeater { model: root.tele && root.tele.temps ? root.tele.temps : []
                                        ColumnLayout { required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; spacing: Design.space12
                                            SiriusDivider { visible: index > 0 }
                                            InfoRow { label: modelData.name
                                                value: modelData.celsius.toFixed(1) + " °C" } } }
                                }
                                SiriusSectionLabel { text: I18n.tr("DETALHES") }
                                SiriusCard {
                                    InfoRow { label: I18n.tr("Carga média")
                                        value: root.tele && root.tele.load
                                            ? root.tele.load.map(v => v.toFixed(2)).join("  ") : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Processos")
                                        value: root.tele && root.tele.processes !== null && root.tele.processes !== undefined
                                            ? String(root.tele.processes) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: "Threads"
                                        value: root.tele && root.tele.threads !== null && root.tele.threads !== undefined
                                            ? root.tele.running + " " + I18n.tr("rodando") + " / " + root.tele.threads : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Tempo ligado")
                                        value: root.tele ? root.fmtUptime(root.tele.uptime) : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Kernel")
                                        value: root.tele ? root.tele.kernel : "—" }
                                }
                            }
                            // REDE
                            ColumnLayout { visible: root.tab === "network"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusListCard {
                                    SiriusSwitchRow { glyph: "\uf1eb"; text: "Wi-Fi"
                                        subtitle: root.wifiState === "enabled"
                                            ? (root.connectedSsid() !== "" ? I18n.tr("Conectado a ") + root.connectedSsid() : I18n.tr("Ligado, sem conexão"))
                                            : I18n.tr("Desligado")
                                        on: root.wifiState === "enabled"
                                        onTapped: { Quickshell.execDetached(["nmcli", "radio", "wifi", root.wifiState === "enabled" ? "off" : "on"]); refreshTimer.restart() } }
                                }
                                RowLayout { Layout.fillWidth: true
                                    SiriusSectionLabel { text: I18n.tr("REDES DISPONÍVEIS") }
                                    IconBtn { glyph: "\uf021"; onTapped: root.wifiScan(true) } }
                                SiriusListCard {
                                    SiriusLoading { visible: root.wifiScanning
                                        text: I18n.tr("Procurando redes…") }
                                    Label { visible: root.wifiScanDenied
                                        text: I18n.tr("A busca de redes foi negada pelo sistema; mostrando só o que já era conhecido.")
                                        font.pixelSize: Design.textSmall; color: Theme.error
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Repeater { model: root.wifiNetworks()
                                        SiriusRow { required property var modelData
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
                                    SiriusEmptyState { glyph: "\uf1eb"; text: I18n.tr("Nenhuma rede encontrada")
                                        subtitle: root.wifiState === "enabled" ? I18n.tr("Toque em atualizar pra reescanear") : I18n.tr("Ligue o Wi-Fi pra ver redes")
                                        visible: root.wifiNetworks().length === 0 && !root.wifiScanning }
                                }
                                SiriusCard { visible: root.wifiPendingSsid !== ""
                                    Label { text: I18n.tr("Senha de ") + root.wifiPendingSsid
                                        font.pixelSize: Design.textBody; font.weight: Design.weightStrong; color: root.ink }
                                    RowLayout { spacing: Design.space10; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 44; radius: Design.radiusMd
                                            color: root.insetBg
                                            TextInput { id: wifiPasswordInput
                                                anchors.fill: parent
                                                anchors.leftMargin: Design.space14; anchors.rightMargin: Design.space14
                                                verticalAlignment: TextInput.AlignVCenter
                                                echoMode: TextInput.Password
                                                color: root.ink; font.pixelSize: Design.textBodyLg
                                                onAccepted: root.wifiConnectWithPassword(text) }
                                            Label { anchors.left: parent.left; anchors.leftMargin: Design.space14
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: wifiPasswordInput.text === ""
                                                text: I18n.tr("Senha da rede")
                                                color: root.faint; font.pixelSize: Design.textBody } }
                                        Rectangle { width: 110; height: 44; radius: Design.radiusMd
                                            color: Theme.primary
                                            scale: connectMa.pressed ? Motion.rowPressScale : 1
                                            Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                            Label { anchors.centerIn: parent
                                                text: root.wifiConnecting ? "…" : I18n.tr("Conectar")
                                                color: Theme.onPrimaryColor
                                                font.pixelSize: Design.textBody; font.weight: Design.weightStrong }
                                            MouseArea { id: connectMa; anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.wifiConnectWithPassword(wifiPasswordInput.text) } } }
                                    Label { visible: root.wifiError !== ""
                                        text: root.wifiError; color: Theme.error
                                        font.pixelSize: Design.textSmall; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true } }
                                SiriusSectionLabel { text: I18n.tr("CONEXÃO ATUAL"); visible: !!(root.netDetails && root.netDetails.connected) }
                                SiriusCard { visible: !!(root.netDetails && root.netDetails.connected)
                                    InfoRow { label: I18n.tr("Interface"); value: root.netDetails ? (root.netDetails.iface || "—") : "—" }
                                    SiriusDivider {}
                                    InfoRow { label: "IP"; value: root.netDetails && root.netDetails.ip ? root.netDetails.ip : I18n.tr("indisponível") }
                                    SiriusDivider {}
                                    InfoRow { label: "Gateway"; value: root.netDetails && root.netDetails.gateway ? root.netDetails.gateway : I18n.tr("indisponível") }
                                    SiriusDivider {}
                                    InfoRow { label: "DNS"; value: root.netDetails && root.netDetails.dns && root.netDetails.dns.length > 0 ? root.netDetails.dns.join(", ") : I18n.tr("indisponível") }
                                    SiriusDivider { visible: !!(root.netDetails && root.netDetails.speed) }
                                    InfoRow { visible: !!(root.netDetails && root.netDetails.speed)
                                        label: I18n.tr("Velocidade do link"); value: root.netDetails && root.netDetails.speed ? root.netDetails.speed : "—" }
                                }
                                SiriusListCard { visible: !!(root.netDetails && root.netDetails.connected)
                                    SiriusRow { glyph: "\uf127"; text: I18n.tr("Desconectar")
                                        subtitle: root.netDetails ? (root.netDetails.connection || "") : ""
                                        onTapped: menusActionProc.act(["network-disconnect", root.netDetails.iface]) }
                                }
                                SiriusSectionLabel { text: I18n.tr("REDES SALVAS"); visible: root.netSaved.length > 0 }
                                SiriusListCard { visible: root.netSaved.length > 0
                                    Repeater { model: root.netSaved
                                        SiriusRow { required property string modelData
                                            glyph: "\uf1eb"; text: modelData
                                            subtitle: root.confirmAction === "forget:" + modelData
                                                ? I18n.tr("Toque de novo pra esquecer esta rede")
                                                : I18n.tr("Toque pra esquecer")
                                            trailingGlyph: "\uf1f8"
                                            onTapped: {
                                                if (root.confirmAction === "forget:" + modelData) {
                                                    root.confirmAction = ""
                                                    menusActionProc.act(["network-forget", modelData])
                                                } else root.confirmAction = "forget:" + modelData
                                            } } }
                                }
                                Label { visible: root.menusError !== ""; text: root.menusError
                                    font.pixelSize: Design.textSmall; color: Theme.error
                                    wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            }
                            // BLUETOOTH
                            ColumnLayout { visible: root.tab === "bluetooth"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusListCard {
                                    SiriusSwitchRow { glyph: "\uf294"; text: "Bluetooth"
                                        subtitle: root.btState === "yes" ? I18n.tr("Ligado") : I18n.tr("Desligado")
                                        on: root.btState === "yes"
                                        onTapped: { Quickshell.execDetached(["bluetoothctl", "power", root.btState === "yes" ? "off" : "on"]); refreshTimer.restart() } }
                                }
                                SiriusSectionLabel { text: I18n.tr("DISPOSITIVOS PAREADOS") }
                                SiriusListCard {
                                    Repeater { model: root.btDevices()
                                        SiriusRow { required property var modelData
                                            glyph: "\uf294"; text: modelData.name
                                            subtitle: (modelData.connected ? I18n.tr("Conectado") : modelData.paired ? I18n.tr("Pareado") : I18n.tr("Disponível — toque pra parear"))
                                                + (root.btInfoFor(modelData.mac) && root.btInfoFor(modelData.mac).battery !== null
                                                    && root.btInfoFor(modelData.mac).battery !== undefined
                                                    ? " · " + I18n.tr("Bateria") + " " + root.btInfoFor(modelData.mac).battery + "%" : "")
                                                + (root.btInfoFor(modelData.mac) && root.btInfoFor(modelData.mac).trusted
                                                    ? " · " + I18n.tr("Confiável") : "")
                                            check: modelData.connected
                                            active: modelData.connected
                                            onTapped: { root.btSelected = modelData.mac
                                                if (modelData.paired)
                                                    Quickshell.execDetached(["bluetoothctl",
                                                        modelData.connected ? "disconnect" : "connect", modelData.mac])
                                                else Quickshell.execDetached(["sh", "-c",
                                                    "bluetoothctl pair \"$1\" && bluetoothctl trust \"$1\"; bluetoothctl connect \"$1\"",
                                                    "sh", modelData.mac])
                                                refreshTimer.restart() } } }
                                    SiriusEmptyState { glyph: "\uf294"; text: I18n.tr("Nenhum dispositivo pareado")
                                        subtitle: I18n.tr("Busque dispositivos pra parear")
                                        visible: root.btDevices().length === 0 }
                                }
                                SiriusSectionLabel { text: I18n.tr("AÇÕES DO DISPOSITIVO"); visible: root.btSelected !== "" }
                                SiriusListCard { visible: root.btSelected !== ""
                                    SiriusRow { glyph: "\uf294"
                                        text: root.btInfoFor(root.btSelected) && root.btInfoFor(root.btSelected).trusted
                                            ? I18n.tr("Não confiar mais") : I18n.tr("Confiar neste dispositivo")
                                        subtitle: root.btSelected
                                        onTapped: { Quickshell.execDetached(["bluetoothctl",
                                            root.btInfoFor(root.btSelected) && root.btInfoFor(root.btSelected).trusted ? "untrust" : "trust",
                                            root.btSelected]); refreshTimer.restart() } }
                                    SiriusRow { glyph: "\uf1f8"
                                        text: root.confirmAction === "btremove:" + root.btSelected
                                            ? I18n.tr("Toque de novo pra esquecer") : I18n.tr("Esquecer dispositivo")
                                        subtitle: I18n.tr("Remove o pareamento")
                                        onTapped: {
                                            if (root.confirmAction === "btremove:" + root.btSelected) {
                                                root.confirmAction = ""
                                                Quickshell.execDetached(["bluetoothctl", "remove", root.btSelected])
                                                root.btSelected = ""; refreshTimer.restart()
                                            } else root.confirmAction = "btremove:" + root.btSelected
                                        } }
                                }
                                SiriusListCard {
                                    SiriusRow { glyph: "\uf002"; text: I18n.tr("Buscar dispositivos")
                                        subtitle: I18n.tr("Scan de 8 segundos"); chevron: true
                                        onTapped: { Quickshell.execDetached(["sh", "-c", "bluetoothctl --timeout 8 scan on"]); scanTimer.restart() } }
                                }
                            }
                            // CLIMA
                            ColumnLayout { visible: root.tab === "weather"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusCard { pad: 20
                                    RowLayout { spacing: Design.space18; Layout.fillWidth: true
                                        SiriusIconBadge { glyph: "\uf0c2"; size: 64; active: true }
                                        ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                                            Label { text: root.weatherTemp()
                                                font.pixelSize: Design.textDisplayMd; font.weight: Design.weightStrong; color: root.ink }
                                            Label { text: root.weatherCond(); font.pixelSize: Design.textBody
                                                color: root.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                            Label { text: Config.weatherCity; visible: Config.weatherCity !== ""
                                                font.pixelSize: Design.textSmall; color: root.faint } }
                                    }
                                    RowLayout { spacing: Design.space10; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 52; radius: Design.radiusMd; color: root.insetBg
                                            ColumnLayout { anchors.centerIn: parent; spacing: Design.space1
                                                Label { text: I18n.tr("UMIDADE"); font.pixelSize: Design.textMicro; font.weight: Design.weightStrong
                                                    color: root.muted; font.letterSpacing: Design.letterSpacingEyebrow
                                                    Layout.alignment: Qt.AlignHCenter }
                                                Label { text: root.weatherPart(2); font.pixelSize: Design.textBodyLg
                                                    font.weight: Design.weightStrong; color: root.ink
                                                    Layout.alignment: Qt.AlignHCenter } } }
                                        Rectangle { Layout.fillWidth: true; height: 52; radius: Design.radiusMd; color: root.insetBg
                                            ColumnLayout { anchors.centerIn: parent; spacing: Design.space1
                                                Label { text: I18n.tr("VENTO"); font.pixelSize: Design.textMicro; font.weight: Design.weightStrong
                                                    color: root.muted; font.letterSpacing: Design.letterSpacingEyebrow
                                                    Layout.alignment: Qt.AlignHCenter }
                                                Label { text: root.weatherPart(3); font.pixelSize: Design.textBodyLg
                                                    font.weight: Design.weightStrong; color: root.ink
                                                    Layout.alignment: Qt.AlignHCenter } } }
                                    }
                                }
                                SiriusCard {
                                    Label { text: I18n.tr("Cidade")
                                        font.pixelSize: Design.textBody; font.weight: Design.weightStrong; color: root.ink }
                                    RowLayout { spacing: Design.space10; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 44; radius: Design.radiusMd
                                            color: root.insetBg
                                            TextInput { id: weatherCityInput
                                                anchors.fill: parent
                                                anchors.leftMargin: Design.space14; anchors.rightMargin: Design.space14
                                                verticalAlignment: TextInput.AlignVCenter
                                                text: Config.weatherCity
                                                color: root.ink; font.pixelSize: Design.textBodyLg
                                                onAccepted: {
                                                    Config.set("weatherCity", text.trim())
                                                    root.weatherData = ""
                                                    if (text.trim() !== "") {
                                                        weatherProc.running = true
                                                        weatherFcProc.running = true
                                                    } } } }
                                        Rectangle { width: 110; height: 44; radius: Design.radiusMd
                                            color: Theme.primary
                                            scale: applyCityMa.pressed ? Motion.rowPressScale : 1
                                            Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                                            Label { anchors.centerIn: parent
                                                text: I18n.tr("Aplicar")
                                                color: Theme.onPrimaryColor
                                                font.pixelSize: Design.textBody; font.weight: Design.weightStrong }
                                            MouseArea { id: applyCityMa; anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: weatherCityInput.accepted() } } } }
                                SiriusListCard {
                                    SiriusRow { glyph: "\uf021"; text: I18n.tr("Atualizar clima")
                                        visible: Config.weatherCity.trim() !== ""
                                        onTapped: { root.weatherData = ""; weatherProc.running = true; weatherFcProc.running = true } }
                                }
                                SiriusSectionLabel { text: I18n.tr("PRÓXIMAS HORAS")
                                    visible: !!(root.weatherFc && root.weatherFc.days && root.weatherFc.days.length > 0) }
                                SiriusCard { visible: !!(root.weatherFc && root.weatherFc.days && root.weatherFc.days.length > 0)
                                    Repeater { model: root.weatherFc && root.weatherFc.days && root.weatherFc.days.length > 0
                                            ? root.weatherFc.days[0].hours : []
                                        InfoRow { required property var modelData
                                            label: modelData.time
                                            value: (modelData.temp !== null && modelData.temp !== undefined ? modelData.temp + "°C" : "—")
                                                + (modelData.rain !== null && modelData.rain !== undefined
                                                    ? " · " + I18n.tr("chuva") + " " + modelData.rain + "%" : "")
                                                + (modelData.desc ? " · " + modelData.desc : "") } }
                                }
                                SiriusSectionLabel { text: I18n.tr("PRÓXIMOS DIAS")
                                    visible: !!(root.weatherFc && root.weatherFc.days && root.weatherFc.days.length > 1) }
                                SiriusCard { visible: !!(root.weatherFc && root.weatherFc.days && root.weatherFc.days.length > 1)
                                    Repeater { model: root.weatherFc && root.weatherFc.days ? root.weatherFc.days : []
                                        InfoRow { required property var modelData
                                            label: modelData.date
                                            value: (modelData.min !== null && modelData.min !== undefined ? modelData.min + "°" : "—")
                                                + " / " + (modelData.max !== null && modelData.max !== undefined ? modelData.max + "°C" : "—") } }
                                    Label { visible: !!(root.weatherFc && root.weatherFc.error)
                                        text: I18n.tr("Previsão indisponível agora.")
                                        font.pixelSize: Design.textSmall; color: root.muted }
                                }
                            }
                            // CALENDARIO
                            // Abre do relogio da barra (menu-clock). Mes
                            // navegavel, hoje marcado, ponto so onde ha
                            // lembrete real; nenhum evento inventado.
                            ColumnLayout { visible: root.tab === "calendar"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusCard { pad: 18
                                    RowLayout { Layout.fillWidth: true; spacing: Design.space10
                                        IconBtn { glyph: "\uf053"; onTapped: root.calShiftMonth(-1) }
                                        Label { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                                            font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong; color: root.ink
                                            text: root.calTitle() }
                                        SiriusChip { text: I18n.tr("Hoje")
                                            selected: root.calOffset === 0 && root.calSelected === ""
                                            onTapped: root.calGoToday() }
                                        IconBtn { glyph: "\uf054"; onTapped: root.calShiftMonth(1) }
                                    }
                                    Item { id: calGridWrap; Layout.fillWidth: true
                                        implicitHeight: calGrid.implicitHeight
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.List
                                        Accessible.name: root.calTitle()
                                        Keys.onLeftPressed: root.calMoveSelection(-1)
                                        Keys.onRightPressed: root.calMoveSelection(1)
                                        Keys.onUpPressed: root.calMoveSelection(-7)
                                        Keys.onDownPressed: root.calMoveSelection(7)
                                        Keys.onPressed: e => {
                                            if (e.key === Qt.Key_PageUp) root.calShiftMonth(-1)
                                            else if (e.key === Qt.Key_PageDown) root.calShiftMonth(1)
                                            else if (e.key === Qt.Key_Home) root.calGoToday()
                                            else return
                                            e.accepted = true
                                        }
                                        GridLayout { id: calGrid; columns: 7
                                            columnSpacing: 4; rowSpacing: 4
                                            anchors.left: parent.left; anchors.right: parent.right
                                            // Troca de mes desliza na direcao da
                                            // navegacao, tokens de conteudo.
                                            x: 0; opacity: 1
                                            Connections { target: root
                                                function onCalOffsetChanged() {
                                                    calGrid.x = root.calDir * Motion.tabShift
                                                    calGrid.opacity = Motion.tabFadeFrom
                                                    calSettle.restart()
                                                } }
                                            ParallelAnimation { id: calSettle
                                                NumberAnimation { target: calGrid; property: "x"
                                                    to: 0; duration: Motion.content
                                                    easing.type: Motion.easeSettle }
                                                NumberAnimation { target: calGrid; property: "opacity"
                                                    to: 1; duration: Motion.content
                                                    easing.type: Motion.easeOut } }
                                            Repeater { model: root.calWeekdays()
                                                Label { required property string modelData; required property int index
                                                    text: modelData; font.pixelSize: Design.textCaption
                                                    font.weight: Design.weightStrong
                                                    color: index === 0 || index === 6 ? root.faint : root.muted
                                                    Layout.alignment: Qt.AlignHCenter } }
                                            Repeater { model: root.calendarCells()
                                                Rectangle { required property var modelData; required property int index
                                                    Layout.fillWidth: true; height: 44; radius: Design.radiusMd
                                                    opacity: modelData.inMonth ? 1 : 0.38
                                                    color: modelData.today ? Theme.primary
                                                         : modelData.date === root.calSelectedDate() ? root.activeBgStrong
                                                         : dayHover.hovered ? root.cardHover : "transparent"
                                                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                                    scale: dayMa.pressed ? Motion.pressScale : 1
                                                    Behavior on scale { NumberAnimation { duration: dayMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                                                    HoverHandler { id: dayHover }
                                                    Label { anchors.centerIn: parent
                                                        anchors.verticalCenterOffset: modelData.hasReminder ? -3 : 0
                                                        text: modelData.day
                                                        font.pixelSize: Design.textBody
                                                        font.weight: modelData.today ? Design.weightStrong : Design.weightBody
                                                        color: modelData.today ? Theme.onPrimaryColor
                                                             : index % 7 === 0 || index % 7 === 6 ? root.muted : root.ink }
                                                    Rectangle { visible: modelData.hasReminder
                                                        width: 5; height: 5; radius: 2.5
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                                                        color: modelData.today ? Theme.onPrimaryColor : Theme.primary }
                                                    MouseArea { id: dayMa; anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            root.calSelected = modelData.date
                                                            if (!modelData.inMonth)
                                                                root.calShiftMonth(modelData.date < root.calDate().toISOString().slice(0, 7) ? -1 : 1)
                                                            calGridWrap.forceActiveFocus()
                                                        } } } }
                                        }
                                    }
                                }
                                SiriusSectionLabel { text: I18n.tr("LEMBRETES") + " · " + root.calSelectedLabel() }
                                SiriusListCard {
                                    Repeater { model: root.dayReminders()
                                        SiriusRow { required property var modelData
                                            glyph: "\uf0f3"; text: modelData.text
                                            subtitle: I18n.tr("Toque pra apagar")
                                            trailingGlyph: "\uf1f8"
                                            onTapped: menusActionProc.act(["reminders", "delete", modelData.id]) } }
                                    SiriusEmptyState { glyph: "\uf073"; text: I18n.tr("Nenhum lembrete neste dia")
                                        subtitle: I18n.tr("Escreva abaixo e toque em Adicionar")
                                        visible: root.dayReminders().length === 0 }
                                }
                                SiriusCard {
                                    RowLayout { spacing: Design.space10; Layout.fillWidth: true
                                        Rectangle { Layout.fillWidth: true; height: 44; radius: Design.radiusMd; color: root.insetBg
                                            TextInput { id: reminderInput
                                                anchors.fill: parent
                                                anchors.leftMargin: Design.space14; anchors.rightMargin: Design.space14
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: root.ink; font.pixelSize: Design.textBodyLg
                                                onAccepted: {
                                                    if (text.trim() !== "") {
                                                        menusActionProc.act(["reminders", "add", root.calSelectedDate(), text.trim()])
                                                        text = ""
                                                    } } }
                                            Label { anchors.left: parent.left; anchors.leftMargin: Design.space14
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: reminderInput.text === ""
                                                text: I18n.tr("Novo lembrete…")
                                                color: root.faint; font.pixelSize: Design.textBody } }
                                        Rectangle { width: 110; height: 44; radius: Design.radiusMd; color: Theme.primary
                                            Label { anchors.centerIn: parent; text: I18n.tr("Adicionar")
                                                color: Theme.onPrimaryColor
                                                font.pixelSize: Design.textBody; font.weight: Design.weightStrong }
                                            MouseArea { anchors.fill: parent
                                                onClicked: reminderInput.accepted() } } }
                                }
                            }
                            // NOTIFICACOES
                            ColumnLayout { visible: root.tab === "notifications"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusListCard {
                                    SiriusSwitchRow { glyph: "\uf1f6"; text: I18n.tr("Não perturbe")
                                        subtitle: Config.dnd ? I18n.tr("Alertas silenciados") : I18n.tr("Alertas ativos")
                                        on: Config.dnd; onTapped: Config.set("dnd", !Config.dnd) }
                                }
                                SiriusSearchField { placeholder: I18n.tr("Buscar no histórico…")
                                    onEdited: t => root.notifQuery = t }
                                Flow { visible: root.notifHistory.length > 0
                                    Layout.fillWidth: true; spacing: Design.space8
                                    Repeater { model: root.notifGroupList()
                                        Rectangle { required property var modelData
                                            width: groupRow.implicitWidth + 24; height: 30
                                            radius: Design.radiusPill; color: Design.surface2
                                            Row { id: groupRow; anchors.centerIn: parent; spacing: Design.space6
                                                Label { text: modelData.app + " (" + modelData.count + ")"
                                                    font.pixelSize: Design.textCaption; color: root.muted
                                                    anchors.verticalCenter: parent.verticalCenter }
                                                Label { text: I18n.tr("limpar")
                                                    font.pixelSize: Design.textCaption; color: Theme.primary
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    MouseArea { anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.clearNotificationGroup(modelData.app) } } } } } }
                                SiriusSectionLabel { text: I18n.tr("HISTÓRICO") }
                                ColumnLayout { spacing: Design.space8; Layout.fillWidth: true
                                    Repeater { model: root.notifItems()
                                        Rectangle { required property var modelData
                                            Layout.fillWidth: true; radius: Design.radiusLg; color: root.cardBg
                                            implicitHeight: notifRow.implicitHeight + 24
                                            RowLayout { id: notifRow; spacing: Design.space12
                                                anchors.fill: parent; anchors.margins: Design.space12
                                                SiriusIconBadge { glyph: "\uf0f3" }
                                                ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                                                    Label { text: modelData.app || I18n.tr("App")
                                                        font.pixelSize: Design.textCaption; font.weight: Design.weightStrong
                                                        color: root.muted; font.letterSpacing: Design.letterSpacingEyebrow
                                                        elide: Text.ElideRight; Layout.fillWidth: true }
                                                    Label { text: modelData.summary || ""
                                                        font.pixelSize: Design.textBody; font.weight: Design.weightLabel; color: root.ink
                                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                                    Label { text: modelData.body || ""; visible: text !== ""
                                                        font.pixelSize: Design.textSmall; color: root.muted
                                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                                    Label { text: modelData.time || ""; visible: text !== ""
                                                        font.pixelSize: Design.textCaption; color: root.faint }
                                                    Flow { spacing: Design.space8
                                                        visible: modelData.actions && modelData.actions.length > 0
                                                        Repeater { model: modelData.actions
                                                            Rectangle { required property var modelData
                                                                width: actLabel.implicitWidth + 24; height: 28
                                                                radius: Design.radiusPill; color: Design.surface2
                                                                Label { id: actLabel; anchors.centerIn: parent
                                                                    text: modelData.text || modelData.identifier || I18n.tr("ação")
                                                                    font.pixelSize: Design.textSmall
                                                                    font.weight: Design.weightLabel }
                                                                MouseArea { anchors.fill: parent
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: modelData.invoke() } } } }
                                                } } } }
                                    SiriusCard { visible: root.notifItems().length === 0
                                        SiriusEmptyState { glyph: "\uf0f3"; text: I18n.tr("Nenhuma notificação")
                                            subtitle: Config.notificationsEnabled ? I18n.tr("Tudo limpo por aqui")
                                                : I18n.tr("As notificações da Sirius estão desligadas. Ligue em Configurações → Sistema para receber avisos aqui.")
                                            visible: root.notifItems().length === 0 }
                                    }
                                }
                                SiriusListCard { visible: root.notifHistory.length > 0
                                    SiriusRow { glyph: "\uf1f8"
                                        text: I18n.tr("Limpar tudo"); onTapped: root.clearNotifications() }
                                }
                            }
                            // CLIPBOARD
                            // Backend proprio (scripts/clipboard.py):
                            // segredo nao entra, limite de itens e
                            // tamanho, fixado mascarado se parecer
                            // segredo. Toque copia e fecha.
                            ColumnLayout { visible: root.tab === "clipboard"; spacing: Design.space14; Layout.fillWidth: true
                                RowLayout { Layout.fillWidth: true; spacing: Design.space10
                                    SiriusSectionLabel { text: I18n.tr("HISTÓRICO DE CÓPIAS")
                                        Layout.fillWidth: true }
                                    Label { text: root.clipItemsData.length + " / 70"
                                        font.pixelSize: Design.textCaption; color: root.faint }
                                    IconBtn { glyph: "\uf021"; onTapped: clipProc.running = true } }
                                SiriusSearchField { placeholder: I18n.tr("Buscar nas cópias…")
                                    onEdited: t => root.clipQuery = t }
                                SiriusCard { pad: 14
                                    RowLayout { spacing: Design.space12; Layout.fillWidth: true
                                        SiriusIconBadge { glyph: "\uf023" }
                                        ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                                            Label { text: I18n.tr("Senhas e tokens ficam fora do histórico")
                                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                                                color: root.ink; Layout.fillWidth: true; elide: Text.ElideRight }
                                            Label { text: I18n.tr("Até 50 cópias. Imagem copiada entra no histórico, inclusive captura com senha. Fixados ficam ao limpar.")
                                                font.pixelSize: Design.textCaption; color: root.muted
                                                Layout.fillWidth: true; elide: Text.ElideRight } } }
                                }
                                SiriusSectionLabel { text: I18n.tr("FIXADOS")
                                    visible: root.clipPinsList().length > 0 }
                                SiriusListCard { visible: root.clipPinsList().length > 0
                                    Repeater { model: root.clipPinsList()
                                        RowLayout { required property var modelData
                                            Layout.fillWidth: true; spacing: Design.space6
                                            Image { visible: modelData.kind === "image"
                                                source: visible ? "file://" + encodeURI(modelData.thumb || "") : ""
                                                Layout.preferredWidth: 72; Layout.preferredHeight: 48
                                                fillMode: Image.PreserveAspectCrop
                                                sourceSize.width: 144; sourceSize.height: 96 }
                                            SiriusRow { glyph: "\uf08d"; badgeActive: true
                                                text: modelData.preview === "Imagem copiada" ? I18n.tr("Imagem copiada") : modelData.preview
                                                subtitle: root.clipMeta(modelData)
                                                onTapped: { root.clipAct(["copy", modelData.id]); root.close() } }
                                            IconBtn { glyph: "\uf1f8"
                                                onTapped: root.clipAct(["delete", modelData.id]) } } }
                                }
                                SiriusSectionLabel { text: I18n.tr("RECENTES")
                                    visible: root.clipHistoryList().length > 0 }
                                SiriusListCard {
                                    Repeater { model: root.clipHistoryList()
                                        RowLayout { id: clipRow
                                            required property var modelData; required property int index
                                            Layout.fillWidth: true; spacing: Design.space6
                                            // Stagger so nos primeiros 8: lista
                                            // longa nao espera o item 30.
                                            opacity: 0
                                            Component.onCompleted: clipIn.start()
                                            SequentialAnimation { id: clipIn
                                                PauseAnimation { duration: index < 8 ? index * Motion.stagger : 0 }
                                                NumberAnimation { target: clipRow; property: "opacity"
                                                    to: 1; duration: Motion.content
                                                    easing.type: Motion.easeOut } }
                                            Image { visible: modelData.kind === "image"
                                                source: visible ? "file://" + encodeURI(modelData.thumb || "") : ""
                                                Layout.preferredWidth: 72; Layout.preferredHeight: 48
                                                fillMode: Image.PreserveAspectCrop
                                                sourceSize.width: 144; sourceSize.height: 96 }
                                            SiriusRow { glyph: root.clipGlyph(modelData.kind)
                                                text: modelData.preview === "Imagem copiada" ? I18n.tr("Imagem copiada") : modelData.preview
                                                subtitle: root.clipMeta(modelData)
                                                trailingGlyph: "\uf0c5"
                                                onTapped: { root.clipAct(["copy", modelData.id]); root.close() } }
                                            IconBtn { glyph: "\uf08d"
                                                onTapped: root.clipAct(["pin", modelData.id]) }
                                            IconBtn { glyph: "\uf1f8"
                                                onTapped: root.clipAct(["delete", modelData.id]) } } }
                                    SiriusEmptyState { glyph: "\uf0ea"; minH: 220
                                        text: root.clipQuery !== "" ? I18n.tr("Nada encontrado")
                                            : I18n.tr("Histórico vazio")
                                        subtitle: root.clipQuery !== ""
                                            ? I18n.tr("Tente outro termo de busca")
                                            : I18n.tr("Copie algo e ele aparece aqui")
                                        visible: root.clipFiltered().length === 0 }
                                }
                                SiriusListCard { visible: root.clipHistoryList().length > 0
                                    SiriusRow { glyph: "\uf1f8"
                                        text: root.confirmAction === "clipwipe"
                                            ? I18n.tr("Toque de novo pra apagar tudo") : I18n.tr("Apagar histórico")
                                        subtitle: I18n.tr("Fixados ficam")
                                        onTapped: {
                                            if (root.confirmAction === "clipwipe") {
                                                root.confirmAction = ""
                                                root.clipAct(["clear"])
                                            } else root.confirmAction = "clipwipe"
                                        } }
                                }
                            }
                            // BATERIA
                            // Principal em destaque (notebook, ou a
                            // escolhida pra barra num desktop); os
                            // outros dispositivos vivem na lista e
                            // no detalhe ao clicar. Sem bateria real,
                            // estado vazio honesto, nada de 0%.
                            ColumnLayout { visible: root.tab === "battery"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusCard { pad: 24; visible: root.batHeadline() !== null
                                    RowLayout { spacing: Design.space20; Layout.fillWidth: true
                                        SiriusIconBadge { size: 72; active: true
                                            glyph: root.batHeadline()
                                                ? BarStats.batteryGlyph(root.batHeadline().kind)
                                                : "\uf240" }
                                        ColumnLayout { Layout.fillWidth: true; spacing: Design.space6
                                            Label { text: root.batHeadline() ? root.batHeadline().pct + "%" : "—"
                                                font.pixelSize: Design.textDisplayLg; font.weight: Design.weightStrong; color: root.ink }
                                            Rectangle { Layout.fillWidth: true; height: 8; radius: 4
                                                color: Design.surface3
                                                Rectangle { height: parent.height; radius: 4; color: Theme.primary
                                                    width: parent.width; transformOrigin: Item.Left
                                                    scale: root.batHeadline()
                                                        ? Math.max(0, Math.min(1, root.batHeadline().pct / 100)) : 0
                                                    Behavior on scale { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } } }
                                            Label { text: root.batHeadline()
                                                    ? root.batName(root.batHeadline()) + " · "
                                                      + root.batStateLabel(root.batHeadline().state)
                                                    : ""
                                                font.pixelSize: Design.textSmall; color: root.muted
                                                elide: Text.ElideRight; Layout.fillWidth: true } }
                                    }
                                }
                                SiriusEmptyState { glyph: "\uf240"; minH: 220
                                    text: I18n.tr("Nenhuma bateria encontrada")
                                    subtitle: I18n.tr("Notebook, celular, controle, fone, mouse e teclado aparecem aqui quando conectados.")
                                    visible: root.batDevices().length === 0 }
                                SiriusSectionLabel { text: I18n.tr("DISPOSITIVOS")
                                    visible: root.batDevices().length > 0 }
                                SiriusListCard { visible: root.batDevices().length > 0
                                    Repeater { model: root.batDevices()
                                        SiriusRow { required property var modelData
                                            glyph: BarStats.batteryGlyph(modelData.kind)
                                            text: root.batName(modelData)
                                            subtitle: root.batKindLabel(modelData.kind) + " · "
                                                + root.batStateLabel(modelData.state)
                                                + (Config.batteryBarChoice === modelData.id
                                                    ? " · " + I18n.tr("Na barra") : "")
                                            trailing: modelData.pct + "%"
                                            active: root.batSelectedDevice()
                                                && root.batSelectedDevice().id === modelData.id
                                            chevron: true
                                            onTapped: root.batSelected = modelData.id } }
                                }
                                SiriusSectionLabel { text: I18n.tr("DETALHES")
                                    visible: root.batSelectedDevice() !== null }
                                SiriusCard { visible: root.batSelectedDevice() !== null
                                    InfoRow { label: I18n.tr("Estado")
                                        value: root.batSelectedDevice()
                                            ? root.batStateLabel(root.batSelectedDevice().state) : "—" }
                                    InfoRow { visible: !!(root.batSelectedDevice() && root.batSelectedDevice().time_to_empty)
                                        label: I18n.tr("Tempo restante")
                                        value: root.batSelectedDevice() && root.batSelectedDevice().time_to_empty
                                            ? root.batSelectedDevice().time_to_empty : "—" }
                                    InfoRow { visible: !!(root.batSelectedDevice() && root.batSelectedDevice().time_to_full)
                                        label: I18n.tr("Tempo pra carregar")
                                        value: root.batSelectedDevice() && root.batSelectedDevice().time_to_full
                                            ? root.batSelectedDevice().time_to_full : "—" }
                                    InfoRow { visible: !!(root.batSelectedDevice() && root.batSelectedDevice().energy_rate)
                                        label: I18n.tr("Consumo agora")
                                        value: root.batSelectedDevice() && root.batSelectedDevice().energy_rate
                                            ? root.batSelectedDevice().energy_rate : "—" }
                                    InfoRow { visible: !!(root.batSelectedDevice() && root.batSelectedDevice().capacity)
                                        label: I18n.tr("Saúde da bateria")
                                        value: root.batSelectedDevice() && root.batSelectedDevice().capacity
                                            ? root.batSelectedDevice().capacity : "—" }
                                    InfoRow { visible: !!(root.batSelectedDevice() && root.batSelectedDevice().technology)
                                        label: I18n.tr("Tecnologia")
                                        value: root.batSelectedDevice() && root.batSelectedDevice().technology
                                            ? root.batSelectedDevice().technology : "—" }
                                    InfoRow { label: I18n.tr("Origem")
                                        value: root.batSelectedDevice()
                                            ? root.batSourceLabel(root.batSelectedDevice().source) : "—" }
                                    Label { visible: !root.batSelectedDevice()
                                            || (!root.batSelectedDevice().time_to_empty
                                                && !root.batSelectedDevice().time_to_full
                                                && !root.batSelectedDevice().energy_rate
                                                && !root.batSelectedDevice().capacity)
                                        text: I18n.tr("Este dispositivo não expõe tempo restante nem saúde.")
                                        font.pixelSize: Design.textSmall; color: root.muted
                                        wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                }
                                SiriusSectionLabel { text: I18n.tr("NA BARRA")
                                    visible: root.batDevices().length > 0 }
                                SiriusListCard { visible: root.batDevices().length > 0
                                    SiriusRow { glyph: "\uf0d0"
                                        text: I18n.tr("Automática")
                                        subtitle: I18n.tr("Notebook se houver, senão o dispositivo de menor carga")
                                        check: Config.batteryBarChoice === "auto"
                                        onTapped: Config.set("batteryBarChoice", "auto") }
                                    SiriusRow { glyph: "\uf03a"
                                        text: I18n.tr("Mostrar a selecionada na barra")
                                        subtitle: root.batSelectedDevice()
                                            ? root.batName(root.batSelectedDevice()) : ""
                                        check: !!(root.batSelectedDevice()
                                            && Config.batteryBarChoice === root.batSelectedDevice().id)
                                        onTapped: if (root.batSelectedDevice())
                                            Config.set("batteryBarChoice",
                                                       root.batSelectedDevice().id) }
                                }
                                SiriusListCard {
                                    SiriusRow { glyph: "\uf021"; text: I18n.tr("Atualizar")
                                        onTapped: batDetailsProc.running = true }
                                }
                            }
                            // PRIVACIDADE
                            ColumnLayout { visible: root.tab === "privacy"; spacing: Design.space14; Layout.fillWidth: true
                                SiriusCard { pad: 20
                                    RowLayout { spacing: Design.space18; Layout.fillWidth: true
                                        SiriusIconBadge { glyph: "\uf06e"; size: 64
                                            active: !!(root.source && root.source.audio && root.source.audio.muted) }
                                        ColumnLayout { Layout.fillWidth: true; spacing: Design.space3
                                            Label { text: I18n.tr("Privacidade"); font.pixelSize: Design.textHeading
                                                font.weight: Design.weightStrong; color: root.ink }
                                            Label { text: I18n.tr("Microfone e alertas")
                                                font.pixelSize: Design.textSmall; color: root.muted }
                                            Label { font.pixelSize: Design.textSmall; color: Theme.primary
                                                text: (root.source && root.source.audio && root.source.audio.muted
                                                        ? I18n.tr("Ninguém te ouve agora")
                                                        : I18n.tr("Microfone ativo"))
                                                    + " · " + (Config.dnd
                                                        ? I18n.tr("Alertas silenciados")
                                                        : I18n.tr("Alertas ativos")) } }
                                    }
                                }
                                SiriusSectionLabel { text: I18n.tr("EM USO AGORA") }
                                SiriusCard {
                                    InfoRow { label: I18n.tr("Microfone")
                                        value: root.privacyData && root.privacyData.mic_apps.length > 0
                                            ? root.privacyData.mic_apps.join(", ") : I18n.tr("Nenhum app usando") }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Câmera")
                                        value: root.privacyData && root.privacyData.camera_apps.length > 0
                                            ? root.privacyData.camera_apps.join(", ") : I18n.tr("Nenhum app usando") }
                                    SiriusDivider {}
                                    InfoRow { label: I18n.tr("Tela compartilhada")
                                        value: root.privacyData && root.privacyData.screen_apps.length > 0
                                            ? root.privacyData.screen_apps.join(", ") : I18n.tr("Nenhum app usando") }
                                    Label { visible: !!(root.privacyData && root.privacyData.error)
                                        text: I18n.tr("Não consegui ler o PipeWire agora.")
                                        font.pixelSize: Design.textSmall; color: Theme.error }
                                }
                                SiriusListCard {
                                    SiriusRow { glyph: "\uf021"; text: I18n.tr("Verificar de novo")
                                        onTapped: privacyProc.running = true }
                                }
                                SiriusSectionLabel { text: I18n.tr("MICROFONE") }
                                SiriusListCard {
                                    SiriusSwitchRow { glyph: "\uf130"; text: I18n.tr("Mutar microfone")
                                        subtitle: root.source && root.source.audio && root.source.audio.muted
                                            ? I18n.tr("Ninguém te ouve agora") : I18n.tr("Microfone ativo")
                                        on: !!(root.source && root.source.audio && root.source.audio.muted)
                                        onTapped: if (root.source && root.source.audio) root.source.audio.muted = !root.source.audio.muted }
                                }
                                SiriusSectionLabel { text: I18n.tr("ALERTAS") }
                                SiriusListCard {
                                    SiriusSwitchRow { glyph: "\uf1f6"; text: I18n.tr("Não perturbe")
                                        subtitle: Config.dnd ? I18n.tr("Alertas silenciados") : I18n.tr("Alertas ativos")
                                        on: Config.dnd; onTapped: Config.set("dnd", !Config.dnd) }
                                    SiriusSwitchRow { glyph: "\uf0f3"; text: I18n.tr("Servidor da Sirius")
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
                    Loader {
                        id: settingsLoader
                        anchors.fill: parent
                        transform: Translate { id: settingsShift }
                        visible: root.isCfg
                        active: root.settingsLoaded
                        sourceComponent: Component {
                            SettingsContent {
                                anchors.fill: parent
                                open: root.open && root.isCfg
                                section: root.isCfg ? root.tab.slice(4) : "tema"
                                onWelcomeRequested: { root.open = false
                                    root.welcomeRequested() }
                                onCloseRequested: root.open = false
                            }
                        }
                        onLoaded: if (root.open && root.isCfg)
                            item.refreshInfo()
                    }
                    // indicador de rolagem discreto
                    SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
                        anchors.bottom: parent.bottom; target: flick
                        shown: !root.isCfg }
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
    // Baterias reais de scripts/battery.py via menus.py: notebook
    // (main) primeiro, dispositivos depois. DisplayDevice composto
    // nao entra na coleta, entao desktop sem nada nao mostra 0%.
    function batDevices() {
        return (batDetails && batDetails.devices) ? batDetails.devices : []
    }
    function batMain() {
        for (const d of batDevices()) if (d.main) return d
        return null
    }
    function batHeadline() {
        // Destaque: a escolhida pra barra, senao o notebook, senao
        // o dispositivo de menor carga (mesma regra da barra).
        const choice = Config.batteryBarChoice
        if (choice && choice !== "auto")
            for (const d of batDevices()) if (d.id === choice) return d
        if (batMain()) return batMain()
        let low = null
        for (const d of batDevices())
            if (!low || d.pct < low.pct) low = d
        return low
    }
    function batSelectedDevice() {
        for (const d of batDevices()) if (d.id === batSelected) return d
        return batHeadline()
    }
    function batName(d) {
        return d.main ? I18n.tr("Bateria do notebook") : d.name
    }
    function batKindLabel(kind) {
        return ({ laptop: I18n.tr("Notebook"), phone: I18n.tr("Celular"),
                  tablet: "Tablet", headphones: I18n.tr("Fone de ouvido"),
                  headset: I18n.tr("Fone de ouvido"),
                  gamepad: I18n.tr("Controle"), mouse: "Mouse",
                  keyboard: I18n.tr("Teclado"), watch: I18n.tr("Relógio"),
                  ups: I18n.tr("Nobreak") })[kind]
            || I18n.tr("Dispositivo")
    }
    function batStateLabel(state) {
        return ({ charging: I18n.tr("Carregando"),
                  discharging: I18n.tr("Descarregando"),
                  full: I18n.tr("Cheia"),
                  "pending-charge": I18n.tr("Aguardando carga"),
                  "pending-discharge": I18n.tr("Aguardando descarga"),
                  "not-charging": I18n.tr("Não carregando"),
                  empty: I18n.tr("Vazia") })[state]
            || I18n.tr("Estado desconhecido")
    }
    function batSourceLabel(source) {
        return ({ upower: "UPower", bluetooth: "Bluetooth",
                  kdeconnect: "KDE Connect",
                  sysfs: I18n.tr("Sistema") })[source] || source
    }
    function calDate() { const n = new Date(); return new Date(n.getFullYear(), n.getMonth() + calOffset, 1) }
    property int calDir: 1
    function calShiftMonth(n) { calDir = n > 0 ? 1 : -1; calOffset += n }
    function calGoToday() { calDir = calOffset > 0 ? -1 : 1; calOffset = 0; calSelected = "" }
    function calTitle() {
        const t = I18n.dateString(calDate(), "MMMM yyyy")
        return t.charAt(0).toUpperCase() + t.slice(1)
    }
    function calWeekdays() {
        // 2023-01-01 foi domingo; nomes saem do locale, nao de lista fixa.
        const out = []
        for (let i = 0; i < 7; i++)
            out.push(I18n.dateString(new Date(2023, 0, 1 + i), "ddd"))
        return out
    }
    function calSelectedLabel() {
        const parts = calSelectedDate().split("-").map(Number)
        return I18n.dateString(new Date(parts[0], parts[1] - 1, parts[2]),
                               "dddd, d MMMM")
    }
    function calMoveSelection(days) {
        const parts = calSelectedDate().split("-").map(Number)
        const d = new Date(parts[0], parts[1] - 1, parts[2] + days)
        calSelected = d.getFullYear() + "-"
            + String(d.getMonth() + 1).padStart(2, "0") + "-"
            + String(d.getDate()).padStart(2, "0")
        const now = new Date()
        calOffset = (d.getFullYear() - now.getFullYear()) * 12
            + d.getMonth() - now.getMonth()
    }
    function calendarCells() {
        // Grade fixa de 42 celulas (6 semanas): altura nao pula entre
        // meses e os dias do mes vizinho aparecem esmaecidos, clicaveis.
        const base = calDate(); const y = base.getFullYear(), m = base.getMonth()
        const first = new Date(y, m, 1).getDay()
        const now = new Date()
        const reminderDates = {}
        for (const r of reminders) reminderDates[r.date] = true
        let cells = []
        for (let i = 0; i < 42; i++) {
            const d = new Date(y, m, 1 - first + i)
            const iso = d.getFullYear() + "-"
                + String(d.getMonth() + 1).padStart(2, "0") + "-"
                + String(d.getDate()).padStart(2, "0")
            cells.push({ day: d.getDate(), date: iso,
                         inMonth: d.getMonth() === m,
                         today: d.getFullYear() === now.getFullYear()
                             && d.getMonth() === now.getMonth()
                             && d.getDate() === now.getDate(),
                         hasReminder: reminderDates[iso] === true })
        }
        return cells
    }
}
