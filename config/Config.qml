pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "barlayout.js" as BarLayout
import "widgetopts.js" as WidgetOpts

// Configuracao central da Sirius. Tudo que a UI de Configuracoes expoe
// vive aqui, aplica na hora (bindings) e persiste em settings.json
// com merge (chaves desconhecidas de outros modulos sao preservadas).
Singleton {
    id: root
    // Ingles e o padrao pra instalacao nova; settings.json existente
    // (ex.: pt-BR do Rafael) sempre vence.
    property string language: "en"
    // Boas-vindas/configuracao inicial: false (ou chave ausente, ex.:
    // settings antigo) abre uma vez; concluir/pular grava true.
    property bool welcomeDone: false
    property string wallpaper: ""
    // Wallpaper animado por shader: id em assets/wallpapers-shader
    // ("" = nenhum, wallpaper comum). O .jpg do mesmo shader fica
    // em wallpaper/current: matugen e quadro estatico de fallback.
    property string wallpaperShader: ""
    property bool wallpaperAnimated: true
    property int wallpaperFps: 30
    property bool wallpaperReactive: true
    property int wallpaperIntensity: 60
    // Perfil do menu de inicio: vazio = ler do sistema da pessoa
    property string profileDisplayName: ""
    property string profileAvatarPath: ""
    // Avatar do perfil: "photo" foto propria ou do sistema, com
    // inicial de fallback; "initial" so a inicial; "logo" uma das
    // variantes da logo da Sirius, guardada em
    // profileAvatarLogo. Logo de distro nao entra no avatar: ela
    // e so do botao de inicio. O fundo do perfil e limpo, sem
    // logo grande nem foto atras.
    property string profileAvatarMode: "photo"
    property string profileAvatarLogo: ""
    // Pasta de wallpapers (recursiva, subpastas incluidas) + recentes
    property string wallpaperDir: Quickshell.env("HOME") + "/Pictures/Wallpapers"
    property var wallpaperRecentDirs: []
    property string scheme: "scheme-tonal-spot"
    property string mode: "dark"
    // Sem wallpaper escolhido a paleta nasce do preset; o wizard
    // oferece wallpaper e ai themeSource vira "wallpaper".
    property string themeSource: "preset"
    property string themePreset: "sirius-noite"
    property var customColors: ({ primary: "#ffb4a3", background: "#141013",
        surface: "#211a1e", text: "#f1e6e2", accent: "#dbc58c" })
    property string barPosition: "top"
    property int barThickness: 46
    property int barMargin: 8
    property int barSideMargin: 10
    property int barSpacing: 8
    property int capsuleRadius: 17
    property real capsuleOpacity: 1.0
    // Estilos de barra superior: cada estilo guarda as proprias opcoes
    // em barStyleSettings[estilo]; barOpt mescla com os padroes.
    // capsulas = atual dele; solida/flutuante/minimalista/macos/gnome/
    // ilhas/transparente fiéis as referencias pesquisadas.
    property string barStyle: "capsulas"
    property var barStyleSettings: ({})
    readonly property var barStyles: [
        {id:"capsulas",name:I18n.tr("Cápsulas")},{id:"solida",name:I18n.tr("Sólida")},
        {id:"flutuante",name:I18n.tr("Flutuante")},{id:"minimalista",name:I18n.tr("Minimalista")},
        {id:"macos",name:"Menu bar (macOS)"},{id:"gnome",name:"GNOME"},
        {id:"ilhas",name:I18n.tr("Ilhas")},{id:"transparente",name:I18n.tr("Transparente")}]
    readonly property var barStyleDefaults: ({
        "capsulas":    {thickness:46,margin:8,sideMargin:10,spacing:8,radius:17,opacity:1.0},
        "solida":      {thickness:40,margin:0,sideMargin:0,spacing:2,radius:8,opacity:0.94},
        "flutuante":   {thickness:52,margin:10,sideMargin:120,spacing:6,radius:26,opacity:0.80},
        "minimalista": {thickness:32,margin:4,sideMargin:14,spacing:10,radius:10,opacity:0.0},
        "macos":       {thickness:30,margin:0,sideMargin:0,spacing:4,radius:6,opacity:0.55},
        "gnome":       {thickness:36,margin:0,sideMargin:0,spacing:4,radius:12,opacity:0.88},
        "ilhas":       {thickness:50,margin:10,sideMargin:10,spacing:4,radius:25,opacity:0.82},
        "transparente":{thickness:44,margin:6,sideMargin:12,spacing:10,radius:14,opacity:0.0}
    })
    function barOpt(key) {
        const stored = (barStyleSettings || {})[barStyle] || {}
        if (stored[key] !== undefined) return stored[key]
        if (barStyle === "capsulas") { // herda valores legados ja configurados
            if (key === "thickness") return barThickness
            if (key === "margin") return barMargin
            if (key === "sideMargin") return barSideMargin
            if (key === "spacing") return barSpacing
            if (key === "radius") return capsuleRadius
            if (key === "opacity") return capsuleOpacity
        }
        const d = barStyleDefaults[barStyle] || barStyleDefaults["capsulas"]
        if (d[key] !== undefined) return d[key]
        for (const s in barStyleDefaults)
            if (barStyleDefaults[s][key] !== undefined)
                return barStyleDefaults[s][key]
        return undefined
    }
    function setBarOpt(key, value) {
        const all = {}; for (const k in barStyleSettings) all[k] = barStyleSettings[k]
        const cur = {}; const prev = all[barStyle] || {}
        for (const k in prev) cur[k] = prev[k]
        cur[key] = value; all[barStyle] = cur
        set("barStyleSettings", all)
        if (barStyle === "capsulas") { // mantem legado em sincronia
            if (key === "thickness") set("barThickness", value)
            if (key === "margin") set("barMargin", value)
            if (key === "sideMargin") set("barSideMargin", value)
            if (key === "spacing") set("barSpacing", value)
            if (key === "radius") set("capsuleRadius", value)
            if (key === "opacity") set("capsuleOpacity", value)
        }
    }
    function setBarStyle(id) { set("barStyle", id) }
    function resetBarStyle() {
        const all = {}; for (const k in barStyleSettings) all[k] = barStyleSettings[k]
        delete all[barStyle]; set("barStyleSettings", all)
    }
    // Altura util dos itens da barra conforme o estilo (capsula/segmento)
    function barCapsuleHeight() {
        const t = barOpt("thickness")
        if (barStyle === "capsulas") return t - 12
        if (barStyle === "ilhas" || barStyle === "flutuante") return t - 16
        return Math.max(22, t - 8)
    }
    property string logoPath: "/usr/share/pixmaps/archlinux-logo.png"
    property string logoDistro: "" // vazio = automatica, distro detectada
    // Cor da logo: "original" | "tema" | "escolhida" | "aleatoria"
    property string logoColorMode: "original"
    property string logoColor: "#7ee7e0"
    property string logoRandomColor: "#cba6f7"
    property var widgetVisibility: ({})
    property var widgetOrder: ["media","recording","tray","privacy","network","bluetooth","audio",
        "clipboard","battery","notifications","clock","caffeine","session"]
    // Layout da barra como Lego: tres zonas, instancias com id
    // proprio, duplicar/remover, espacador/separador/texto.
    // widgetOrder segue gravado como espelho dos ids da direita
    // (compatibilidade e rollback); barLayout e a fonte.
    // Analisador fica fora: centro fixo por decisao do autor.
    property var barLayout: BarLayout.defaults()
    // Layout proprio por monitor: { nomeDaTela: layout }. Sem
    // entrada, o monitor usa o layout geral. Um monitor so nunca
    // cria entrada e nada muda.
    property var barLayoutsByScreen: ({})
    // Autohide da barra: "off" (padrao, maquina fraca), "autohide"
    // some e revela na borda, "intellihide" some so quando uma
    // janela invade a faixa da barra. Nos dois modos a barra
    // sobrepoe ao revelar, sem empurrar janela a cada hover.
    property string barAutohide: "off"
    property int barAutohideDelay: 700
    // Largura da barra em % da tela (100 = tela toda, padrao) e
    // alinhamento quando menor que a tela.
    property int barWidthPercent: 100
    property string barAlign: "center"
    property bool dockEnabled: false
    property var pinned: []
    // Dock unica: a Base, barra inferior fundida de largura total
    // (a barra de cima some e launcher/busca/apps/workspaces/
    // status/tray/relogio vivem nela). dockStyle fica gravado
    // so pra migracao: qualquer estilo antigo salvo (capsula, ilha,
    // notch, grade, minima e os legados mac/orbita/windows/tarefas/
    // trilho/pilula/prateleira/nuvem/lista/rotulos/transparente/
    // minimalista/esquerda/direita, ou qualquer outro) cai pra Base
    // em migrateDockStyle(), sem religar a dock.
    property string dockStyle: "base"
    // Opcoes da Base em dockStyleSettings["base"]; dockOpt mescla
    // com dockDefaults. Chave fora de dockDefaults nao e opcao da
    // Base (magnificacao/posicao/raio/rotulos eram dos estilos
    // removidos) e nao entra nem pela migracao nem por setDockOpt.
    property var dockStyleSettings: ({})
    // Nomes proprios, descritivos do comportamento (nada de outro
    // sistema): capsula=magnifica no vidro fixo, ilha=apps+widgets,
    // base=barra inferior fundida com a barra de cima
    // de largura total (a barra de cima some e vive nela),
    // notch=colada so com abertos, grade=duas fileiras, minima=sem fundo.
    readonly property var dockStyles: [
        {id:"base",name:I18n.tr("Base")},
        {id:"pier",name:I18n.tr("Píer")},{id:"prisma",name:I18n.tr("Prisma")},
        {id:"veu",name:I18n.tr("Véu")},{id:"sintonia",name:I18n.tr("Sintonia")},{id:"vidro",name:I18n.tr("Vidro")}]
    // Estilos fundidos: a barra de cima some e os widgets dela
    // vivem na dock (nunca nos dois lugares).
    readonly property bool dockFused: dockEnabled
        && dockStyle === "base"
    readonly property var dockStyleMigration: ({
        "mac":"capsula","minimalista":"capsula","orbita":"capsula",
        "prateleira":"capsula","esquerda":"base","direita":"base","trilho":"base",
        "windows":"base","tarefas":"base","pilula":"capsula",
        "transparente":"veu","nuvem":"veu","rotulos":"base",
        "lista":"base","capsula":"pier","ilha":"pier",
        "notch":"base","grade":"base","minima":"veu" })
    function migrateDockStyle() {
        const map = dockStyleMigration
        if (map[dockStyle]) set("dockStyle", map[dockStyle])
        const all = {}; let changed = false
        for (const k in dockStyleSettings) {
            const nk = map[k] || k
            if (nk !== k) changed = true
            if (!all[nk]) all[nk] = dockStyleSettings[k]
        }
        if (changed) set("dockStyleSettings", all)
    }
    readonly property var dockStyleDefaults: ({
        "capsula": {iconSize:52,magnification:0.65,spacing:6,opacity:0.32,blur:true,radius:24,position:"bottom",autohide:"off",autohideDelay:800,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:true},
        "ilha":    {iconSize:42,magnification:0.35,spacing:6,opacity:0.55,blur:true,radius:28,position:"bottom",autohide:"intellihide",autohideDelay:700,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:false,widgets:true},
        "base":    {iconSize:38,magnification:0,spacing:6,opacity:0.85,blur:true,radius:0,position:"bottom",autohide:"off",autohideDelay:800,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:false,widgets:true,winStart:true,winSearch:true,winTray:true,winClock:true,winAlign:"center",winReserve:true},
        "notch":   {iconSize:38,magnification:0,spacing:5,opacity:0.9,blur:true,radius:18,position:"bottom",autohide:"intellihide",autohideDelay:450,indicators:true,labels:false,pinned:false,showOpen:true,preview:true,trash:false},
        "grade":   {iconSize:40,magnification:0,spacing:10,opacity:0.7,blur:true,radius:24,position:"bottom",autohide:"off",autohideDelay:900,indicators:true,labels:true,pinned:true,showOpen:true,preview:false,trash:false},
        "minima":  {iconSize:44,magnification:0.35,spacing:14,opacity:0,blur:false,radius:24,position:"bottom",autohide:"off",autohideDelay:800,indicators:true,labels:false,pinned:true,showOpen:true,preview:false,trash:false},
        "pier":    {iconSize:48,magnification:0.22,spacing:10,opacity:0.82,blur:true,radius:22,position:"bottom",autohide:"intellihide",autohideDelay:700,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:true,lift:true},
        "prisma":  {iconSize:46,magnification:0.55,spacing:8,opacity:0.42,blur:true,radius:26,position:"bottom",autohide:"off",autohideDelay:800,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:true},
        "veu":     {iconSize:50,magnification:0.68,spacing:6,opacity:0.42,blur:true,radius:20,position:"bottom",autohide:"intellihide",autohideDelay:550,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:false,pill:true},
        "vidro":   {iconSize:44,magnification:0.45,spacing:4,opacity:0.28,blur:true,radius:18,position:"bottom",autohide:"off",autohideDelay:800,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:true},
        "sintonia":{iconSize:42,magnification:0.25,spacing:8,opacity:0.85,blur:true,radius:20,position:"bottom",autohide:"off",autohideDelay:800,indicators:true,labels:false,pinned:true,showOpen:true,preview:true,trash:false,vu:true}
    })

    function dockOpt(key) {
        const stored = (dockStyleSettings || {})[dockStyle] || {}
        if (stored[key] !== undefined) return stored[key]
        // compat: Orbita herda os valores legados ja configurados
        if (dockStyle === "capsula") {
            if (key === "iconSize") return dockIconSize
            if (key === "magnification") return dockMagnification
            if (key === "position") return dockPosition
        }
        const d = dockStyleDefaults[dockStyle] || dockStyleDefaults["capsula"]
        if (d[key] !== undefined) return d[key]
        // chave de outro estilo (ex.: winStart fora do windows):
        // padrao daquele estilo, nunca undefined pra UI
        for (const s in dockStyleDefaults)
            if (dockStyleDefaults[s][key] !== undefined)
                return dockStyleDefaults[s][key]
        return undefined
    }
    function setDockOpt(key, value) {
        const all = {}; for (const k in dockStyleSettings) all[k] = dockStyleSettings[k]
        const cur = {}; const prev = all[dockStyle] || {}
        for (const k in prev) cur[k] = prev[k]
        cur[key] = value; all[dockStyle] = cur
        set("dockStyleSettings", all)
        if (dockStyle === "capsula") { // mantem legado em sincronia
            if (key === "iconSize") set("dockIconSize", value)
            if (key === "magnification") set("dockMagnification", value)
            if (key === "position") set("dockPosition", value)
        }
    }
    function setDockStyle(id) { set("dockStyle", dockStyleMigration[id] || id) }
    function resetDockStyle() {
        const all = {}; for (const k in dockStyleSettings) all[k] = dockStyleSettings[k]
        delete all[dockStyle]; set("dockStyleSettings", all)
    }
    property real panelOpacity: 0.72
    property int panelRadius: 24
    // Menus moviveis: posicao por menu (panel, compact, launcher,
    // player, power, shelf). Ausente ou mode "anchored" = nasce
    // onde sempre nasceu. mode "free" guarda x/y normalizados e o
    // monitor; ver components/MenuMover.qml.
    property var menuPositions: ({})
    function setMenuPosition(key, value) {
        const next = {}; for (const k in menuPositions)
            next[k] = menuPositions[k]
        next[key] = value; set("menuPositions", next)
    }
    function resetMenuPositions() { set("menuPositions", {}) }
    property bool panelBlur: true
    // Tom das superficies: "cinza" (padrao, cinza tingido pela
    // paleta, aprovado 2027-01-01) ou "preto-profundo" pra quem
    // prefere. Padrao conservador; teto alto e opt-in.
    property string surfaceTone: "cinza"
    // Vidro nos menus: translucido + blur do fundo atras.
    // Desligado por padrao (menus opacos, leves, gosto do Rafael);
    // quem tem PC forte liga e controla a forca no slider de
    // opacidade (teto 0.72 com vidro, menos = mais vidro).
    property bool panelGlass: false
    // Material dos menus (transparencia/blur, 2027-01-01). Vazio =
    // legado: deriva do panelGlass (vidro se ligado, translucido
    // se nao), entao config antiga nao muda de visual. Materiais
    // leves: opaco e mica (sem blur, mica tingida pela paleta).
    // Vidro fosco/tingido usam o kawase do Hyprland; acrilico,
    // aurora, gotas, fluido, geada, nevoa, miragem, prisma,
    // ondulacao e agua sao as variantes decoration.blur.variant
    // do Hyprland 0.57 (globais do compositor, opt-in, custam
    // mais GPU). Padrao conservador; teto alto e escolha.
    property string panelMaterial: ""
    // Onde o blur atras vale: "ambos" (padrao, comportamento de
    // sempre), "menus", "barra" ou "nenhum" (namespace fora da
    // regra de blur do Hyprland).
    property string panelBlurScope: "ambos"
    readonly property string panelMaterialEffective: panelMaterial !== ""
        ? panelMaterial : (panelGlass ? "vidro" : "translucido")
    readonly property bool panelMaterialGlass: ["vidro", "acrilico",
        "tingido", "aurora", "gotas", "fluido", "geada", "nevoa",
        "miragem", "prisma", "ondulacao", "agua"]
        .indexOf(panelMaterialEffective) >= 0
    readonly property bool panelBlurActive: (panelBlur || panelMaterialGlass)
        && panelMaterialEffective !== "opaco"
        && panelMaterialEffective !== "mica"
        && panelBlurScope !== "barra" && panelBlurScope !== "nenhum"
    readonly property bool barBlurActive: panelBlur
        && (panelBlurScope === "ambos" || panelBlurScope === "barra")
    readonly property real panelOpacityEffective:
        panelMaterialEffective === "opaco" ? 1
        : panelMaterialEffective === "mica"
            ? Math.max(panelOpacity, 0.94)
        : panelMaterialGlass ? Math.min(panelOpacity, 0.72)
        : panelOpacity
    // Troca o material mantendo panelGlass (legado) e a variante
    // do Hyprland em sincronia. A variante e global do
    // compositor: vale pra janelas translucidas tambem.
    function setPanelMaterial(id) {
        const variants = { acrilico: "acrylic", aurora: "aurora",
            gotas: "drops", fluido: "fluid_jar", geada: "frost",
            nevoa: "haze", miragem: "heat_shimmer", prisma: "prism",
            ondulacao: "ripple", agua: "water" }
        set("panelMaterial", id)
        set("panelGlass", ["vidro", "acrilico", "tingido", "aurora",
            "gotas", "fluido", "geada", "nevoa", "miragem", "prisma",
            "ondulacao", "agua"].indexOf(id) >= 0)
        sysSet("sysBlurVariant", variants[id] || "kawase", ["apply-hypr"])
    }
    property string fontFamily: "Lexend"
    property real fontScale: 1.0
    property bool analyzerEnabled: false
    property string analyzerColorMode: "minimeters"
    property var analyzerColors: ({ low: "#00d5ff", mid: "#6a00ff", high: "#ff5a00" })
    property int analyzerWidth: 380
    property bool analyzerMeters: true
    property string analyzerStyle: "espectro"
    property var analyzerModulesLeft: ["tp"]
    property var analyzerModulesRight: ["lufs"]
    property bool analyzerDemo: false
    // Personalizacao do analisador (padroes = espectro aprovado)
    property int analyzerFps: 60
    property int analyzerBands: 96
    property int analyzerSmoothing: 55
    property bool analyzerPeakHold: true
    property string analyzerScale: "db42"
    property int analyzerGain: 100
    property bool analyzerAgc: true
    // Modo honesto: espectro sem maquiagem (sem reforco de pontas,
    // sem inclinacao, sem AGC, sensitivity neutra do cava). O padrao
    // continua o visual aprovado; honesto e opt-in explicito.
    property bool analyzerHonest: false
    property string analyzerBackground: "automatico"
    property int analyzerBgOpacity: 100
    property int analyzerLowFreq: 20
    property int analyzerHighFreq: 20000
    // Modulos laterais efetivos: analyzerMeters desligado esconde
    // tp/lufs sem apagar a escolha guardada nos dois lados.
    function analyzerModules(side) {
        const list = side === "left" ? analyzerModulesLeft : analyzerModulesRight
        return analyzerMeters ? list : list.filter(m => m !== "tp" && m !== "lufs")
    }
    function analyzerModuleWidth(m) {
        return m === "faixa" ? 170 : m === "mini" ? 120 : m === "tp" ? 76
             : m === "correlacao" ? 84 : (m === "lufs-i" || m === "lufs-m") ? 88 : 66
    }
    function analyzerSideWidth(side) {
        let w = 0
        for (const m of analyzerModules(side)) w += analyzerModuleWidth(m) + 8
        return w
    }
    // Largura total do analisador (capsula da barra e janela dele
    // usam a mesma conta, senao desalinham do centro).
    function analyzerTotalWidth(winMode) {
        const center = analyzerStyle === "minimalista" ? 0
            : winMode ? Math.min(analyzerWidth, 240) : analyzerWidth
        return Math.max(120, analyzerSideWidth("left") + center
            + analyzerSideWidth("right")
            + (analyzerStyle === "minimalista" ? 8 : 16))
    }
    readonly property var logoDistros: [
        {id:"archlinux",name:I18n.tr("Arch")},{id:"debian",name:I18n.tr("Debian")},{id:"ubuntu",name:I18n.tr("Ubuntu")},
        {id:"fedora",name:I18n.tr("Fedora")},{id:"mint",name:I18n.tr("Mint")},{id:"opensuse",name:"openSUSE"},
        {id:"nixos",name:I18n.tr("NixOS")},{id:"gentoo",name:I18n.tr("Gentoo")},{id:"manjaro",name:I18n.tr("Manjaro")},
        {id:"popos",name:I18n.tr("Pop!_OS")},{id:"endeavouros",name:I18n.tr("EndeavourOS")},{id:"kali",name:I18n.tr("Kali")},
        {id:"alpine",name:I18n.tr("Alpine")},{id:"void",name:I18n.tr("Void")},{id:"slackware",name:I18n.tr("Slackware")},
        {id:"elementary",name:"elementary"},{id:"zorin",name:I18n.tr("Zorin")},{id:"garuda",name:I18n.tr("Garuda")},
        {id:"cachyos",name:I18n.tr("CachyOS")},{id:"artix",name:I18n.tr("Artix")},{id:"rhel",name:I18n.tr("RHEL")},
        {id:"solus",name:I18n.tr("Solus")},{id:"deepin",name:I18n.tr("Deepin")},{id:"mx",name:I18n.tr("MX Linux")}]
    function logoSource(id) { return "file://" + Quickshell.shellDir + "/assets/logos/" + id + ".svg" }
    // Variantes da logo da Sirius para o avatar: so a logo da
    // shell, nas cores principais. Separado de logoDistros de
    // proposito, que e a grade do botao de inicio. Cor vazia =
    // segue o tema, a UI resolve com Theme.primary/onPrimaryColor.
    // Ambar e laranja sao matizes distintos, violeta cobre o roxo.
    readonly property var avatarLogos: [
        {id:"sirius-tema",name:I18n.tr("Sirius (tema)"),color:"",onColor:""},
        {id:"sirius-vermelho",name:I18n.tr("Sirius vermelho"),color:"#e5484d",onColor:"#ffffff"},
        {id:"sirius-laranja",name:I18n.tr("Sirius laranja"),color:"#f2762e",onColor:"#2e1605"},
        {id:"sirius-ambar",name:I18n.tr("Sirius âmbar"),color:"#f2a93b",onColor:"#2e1c05"},
        {id:"sirius-amarelo",name:I18n.tr("Sirius amarelo"),color:"#f2d13b",onColor:"#2e2705"},
        {id:"sirius-verde",name:I18n.tr("Sirius verde"),color:"#3fbf8f",onColor:"#06251a"},
        {id:"sirius-azul",name:I18n.tr("Sirius azul"),color:"#4f8ff7",onColor:"#ffffff"},
        {id:"sirius-violeta",name:I18n.tr("Sirius violeta"),color:"#7c6cf0",onColor:"#ffffff"},
        {id:"sirius-rosa",name:I18n.tr("Sirius rosa"),color:"#f27bb5",onColor:"#33101f"},
        {id:"sirius-branco",name:I18n.tr("Sirius branco"),color:"#f2f2f5",onColor:"#17171c"},
        {id:"sirius-preto",name:I18n.tr("Sirius preto"),color:"#17171c",onColor:"#f2f2f5"}]
    function avatarLogoVariant(id) {
        return avatarLogos.find(v => v.id === id) || avatarLogos[0]
    }
    function randomLogoColor() {
        // Cor viva aleatoria (HSL: saturacao/luz fixas pra nao sair apagada)
        const h = Math.random(), s = 0.72, l = 0.62
        const c = Qt.hsla(h, s, l, 1)
        const hex = v => Math.round(v * 255).toString(16).padStart(2, "0")
        set("logoRandomColor", "#" + hex(c.r) + hex(c.g) + hex(c.b))
        set("logoColorMode", "aleatoria")
    }
    function setLogo(id) {
        set("logoDistro", id)
        set("logoPath", id === "" ? ""
            : Quickshell.shellDir + "/assets/logos/" + id + ".svg")
    }
    // Lancamento de apps com ambiente de sessao garantido.
    // entry.execute() herda o ambiente da shell; se ela subiu fora da
    // sessao grafica (SSH/nohup, sem DISPLAY), apps X11/Electron
    // (Spotify, Discord, Steam) morrem em silencio. systemd-run --user
    // usa o ambiente do gerenciador do usuario, que o Hyprland alimenta
    // com DISPLAY/WAYLAND_DISPLAY/XDG_CURRENT_DESKTOP corretos.
    function launchCommand(cmd) {
        const clean = (cmd || []).filter(a => a !== "" && !/^%[a-zA-Z]$/.test(a)
            && !/^--[^=]+=$/.test(a))
        if (clean.length === 0) return
        Quickshell.execDetached(["systemd-run", "--user", "--collect",
            "--quiet", "--"].concat(clean))
    }
    function launchApp(entry) {
        if (!entry) return
        let cmd = entry.command || []
        if (cmd.length === 0) { entry.execute(); return }
        if (entry.runInTerminal) cmd = ["kitty", "-e"].concat(cmd)
        launchCommand(cmd)
    }
    // Sistema (scripts/system.py aplica de verdade)
    property real sysAppsOpacity: 1.0
    property real sysAppsOpacityInactive: 1.0
    property bool sysBlurEnabled: true
    property int sysBlurSize: 2
    property int sysBlurPasses: 2
    // Blur do Hyprland (decoration.blur): variante e modulacoes.
    // Padroes = os do Hyprland/tela do Rafael (size 2, passes 2,
    // vibrancy 0.1696); o resto e opt-in nas configuracoes.
    property string sysBlurVariant: "kawase"
    property real sysBlurNoise: 0.0117
    property real sysBlurContrast: 0.8916
    property real sysBlurBrightness: 1.0
    property real sysBlurVibrancy: 0.1696
    property real sysBlurVibrancyDarkness: 0
    property real sysBlurIgnoreAlpha: 0.3
    property bool sysBlurXray: false
    property bool sysBlurPopups: false
    property bool sysBlurSpecial: false
    property bool sysBlurProportional: false
    property bool sysShadows: true
    // Borda das janelas (scripts/system.py): "tema" segue a paleta
    // efetiva (gradiente primary->tertiary), "fixa" cor escolhida,
    // "sem" border_size 0, "sistema" nao gerencia (vale o
    // hyprland.lua do usuario). Padrao tema: convidado sem wallpaper
    // nasce com a borda do preset, nao com o azul de exemplo.
    property string sysBorderMode: "tema"
    property int sysBorderSize: 1
    property bool sysBorderGradient: true
    property string sysBorderColor: "#ffb4aa"
    // Captura de tela (modules/capture + scripts/capture.py).
    // captureDir vazio = XDG Pictures/Screenshots (respeita ~/Imagens
    // via user-dirs); preenchido e a pasta exata escolhida.
    property string captureDir: ""
    property bool captureCopy: true
    property bool captureAnnotate: false
    property bool captureFlash: true
    property bool captureSound: false
    property string captureFormat: "png"
    property bool captureRecordAudio: false
    property var sysAppOpacity: ({})
    property string sysTermShell: "/usr/bin/zsh"
    property string sysTermFont: "JetBrainsMono Nerd Font Mono"
    property real sysTermFontSize: 12
    property real sysTermOpacity: 0.35
    property int sysTermBlur: 0
    property string sysTermCursor: "block"
    property int sysTermPadding: 0
    property bool sysZshAutosuggestions: true
    property bool sysZshSyntax: true
    property bool sysZshStarship: true
    property bool sysZshFzf: true
    // Terminal (scripts/terminal.py: temas, presets, plugins, shells)
    property string sysTermTheme: "atual"
    property bool sysTermLigatures: true
    property int sysTermCursorTrail: 3
    property bool sysTermCursorBlink: true
    property int sysTermLineHeight: 100
    property string sysTermTabBar: "hidden"
    property bool sysTermDecorations: false
    property int sysTermScrollback: 2000
    property bool sysTermBell: false
    property bool sysTermCopySelect: false
    property string sysStarshipPreset: "original"
    // Fastfetch: arte escolhida ("" = Sirius nao gerencia o
    // config.jsonc), cor paleta|distro|mono e sorteio por terminal.
    property string sysFastfetchArt: ""
    property string sysFastfetchColor: "paleta"
    property bool sysFastfetchRandom: false
    property var sysZshPlugins: []
    property var sysFishPlugins: []
    property string sysTermEmulator: "kitty"
    property string sysGtkTheme: "adw-gtk3-dark"
    property string sysIconTheme: "Papirus-Dark"
    property string sysCursorTheme: "Bibata-Modern-Classic"
    property bool sysFirefoxDynamic: true
    property bool sysZenDynamic: true
    property bool sysChromiumDynamic: true
    property string sysSpicetifyScheme: "Dark"
    // Spicetify: so o Sirius Editorial (editorial, so CSS, fonte moderna)
    property string sysSpicetifyTheme: "sirius"
    property bool sysSpicetifyFollow: true
    property string sysSpicetifyStyle: "editorial"
    property string sysSpicetifyCorners: "suaves"
    property string sysSpicetifyFont: "geist"
    property bool sysSpicetifyHideExtras: false
    property string sysDefaultBrowser: "firefox.desktop"
    property string sysDefaultTerminal: "kitty.desktop"
    property string sysDefaultFiles: "org.gnome.Nautilus.desktop"
    property string sysDefaultEditor: "micro.desktop"
    property string sysDefaultPlayer: "mpv.desktop"
    property string sysDefaultImage: "imv.desktop"
    property string sysMonoFont: "JetBrainsMono Nerd Font"
    property bool sysNvimTransparent: false
    property string sysDaw: "waveform14.desktop"
    // Secoes opcionais recolhidas atras de interruptor (auditoria
    // de menus): desligadas mostram so o interruptor. Instalacao
    // nova nasce desligada; quem ja tinha settings migra ligado
    // (migrateOptionalSections), sem esconder o que ja usava.
    property bool musicSectionEnabled: false
    property bool gamesSectionEnabled: false
    property int sysSampleRate: 48000
    property int sysQuantum: 1024
    property bool sysHyprAnimations: true
    property bool sysTearing: false
    property string sysPerfProfile: "equilibrado"
    property string sysMonitorMode: "1920x1080@60"
    property real sysMonitorScale: 1.0
    property int sysMonitorTransform: 0
    property bool sysNightLight: false
    property int sysNightTemp: 4000
    // Teclado (input do Hyprland via scripts/system.py). "sistema"/-1 =
    // nao gerenciar: o bloco input some do arquivo gerenciado e vale o
    // hyprland.lua do usuario. So vira explicito quando ele escolhe.
    property string sysKeyboardLayout: "sistema"
    property string sysKeyboardVariant: ""
    property string sysKeyboardSecondary: ""
    property string sysKeyboardSwitch: "alt_shift"
    property int sysKeyboardRepeatRate: -1
    property int sysKeyboardRepeatDelay: -1
    property string sysKeyboardNumlock: "sistema"
    property string sysKeyboardResolveBinds: "sistema"
    property string sysKeyboardCaps: "padrao"
    property string sysKeyboardCompose: "padrao"
    // Aviso OSD ao ativar/desativar Caps e Num Lock
    property bool lockOsdEnabled: true
    // Sirius Player (expande do analisador)
    property bool playerEnabled: true
    // Prateleira de arquivos na borda direita (arrastar e soltar)
    property bool shelfEnabled: true
    property bool playerTrackOsd: true
    // Jogos: modo jogo + wrapper de lancamento (Games.qml aplica/restaura)
    property bool gameModeEnabled: false
    property bool gameDnd: true
    property bool gameCaffeine: true
    property bool gameReduceAnimations: false
    property bool gameAnalyzerOff: false
    property bool gameUseGamemode: true
    property bool gameUseMangohud: false
    property bool gameUseGamescope: false
    property string gameHudPreset: "compacto"  // minimo|compacto|completo (games.py)
    property int gameFpsLimit: 0
    property int gameGamescopeWidth: 1920
    property int gameGamescopeHeight: 1080
    property int gameGamescopeRefresh: 60
    property string gameGpuProfile: "auto"  // auto|performance|economy
    property string gameCpuGovernor: "schedutil"
    property string gameLaunchOptions: ""
    readonly property bool sysKeyboardManaged: sysKeyboardLayout !== "sistema"
        || sysKeyboardSecondary !== "" || sysKeyboardRepeatRate >= 0
        || sysKeyboardRepeatDelay >= 0 || sysKeyboardNumlock !== "sistema"
        || sysKeyboardResolveBinds !== "sistema"
        || sysKeyboardCaps !== "padrao" || sysKeyboardCompose !== "padrao"
    function setKeyboardLayout(id) {
        if (id === "sistema") {
            set("sysKeyboardLayout", "sistema"); set("sysKeyboardVariant", "")
            set("sysKeyboardSecondary", "")
        } else {
            const parts = id.split(":")
            set("sysKeyboardLayout", parts[0])
            set("sysKeyboardVariant", parts[1] || "")
            if (sysKeyboardSecondary === id) set("sysKeyboardSecondary", "")
        }
        sysRun(["apply-hypr"])
    }
    function resetKeyboard() {
        set("sysKeyboardLayout", "sistema"); set("sysKeyboardVariant", "")
        set("sysKeyboardSecondary", ""); set("sysKeyboardSwitch", "alt_shift")
        set("sysKeyboardRepeatRate", -1); set("sysKeyboardRepeatDelay", -1)
        set("sysKeyboardNumlock", "sistema")
        set("sysKeyboardResolveBinds", "sistema")
        set("sysKeyboardCaps", "padrao"); set("sysKeyboardCompose", "padrao")
        sysRun(["apply-hypr"])
    }
    function sysSet(key, value, cmd) { set(key, value); if (cmd) sysRun(cmd) }
    property var sysPending: ({})
    Timer { id: sysTimer; interval: 650
        onTriggered: {
            const p = root.sysPending; root.sysPending = ({})
            for (const k in p) Quickshell.execDetached(["python3",
                Quickshell.shellDir + "/scripts/system.py"].concat(p[k]))
        } }
    function sysRun(args) {
        // Coalesce rajadas (arrastar slider disparava um hyprctl reload
        // por passo): so a ultima chamada de cada comando roda, 650ms
        // apos a ultima mudanca, com settings.json ja gravado (250ms).
        const next = {}; for (const k in sysPending) next[k] = sysPending[k]
        next[args[0]] = args; sysPending = next; sysTimer.restart()
    }
    function setAppOpacity(cls, value) {
        const next = {}; for (const k in sysAppOpacity) next[k] = sysAppOpacity[k]
        if (value >= 0.999) delete next[cls]; else next[cls] = value
        set("sysAppOpacity", next)
    }
    // Desktop estilo Pentad: widgets em grade sobre o wallpaper.
    // Usuario novo nasce SEM widget (decisao de Rafael 2026-12-29);
    // desktopDefaultWidgets e so o layout sugerido do "restaurar",
    // adicionar continua pelo botao direito. Settings existente vence.
    property bool desktopEnabled: true
    property bool desktopGridShow: false
    property string desktopStyle: "vidro"
    readonly property var desktopDefaultWidgets: [
        { uid: "clock-1", type: "clock", col: 0, row: 0, w: 3, h: 2, style: "padrao", text: "" },
        { uid: "weather-1", type: "weather", col: 3, row: 0, w: 2, h: 2, style: "padrao", text: "" },
        { uid: "calendar-1", type: "calendar", col: 11, row: 0, w: 2, h: 2, style: "padrao", text: "" },
        { uid: "media-1", type: "media", col: 0, row: 2, w: 3, h: 2, style: "padrao", text: "" },
        { uid: "system-1", type: "system", col: 3, row: 2, w: 2, h: 2, style: "padrao", text: "" },
        { uid: "notes-1", type: "notes", col: 11, row: 2, w: 2, h: 2, style: "padrao", text: "" },
        { uid: "analyzer-1", type: "analyzer", col: 3, row: 4, w: 2, h: 1, style: "padrao", text: "" }
    ]
    property var desktopWidgets: []
    // Dashboards: presets de layout do desktop com UM dono so
    // (dashboardPreset). "" = nenhum (layout do usuario), ou
    // "classico" | "terminal" | "musica" | "minimal" -- nunca dois
    // ao mesmo tempo, sem flag por preset brigando pelo
    // desktopWidgets. Usuario novo nasce SEM ("" e nenhum widget
    // forcado). Ligar do zero guarda o layout atual em
    // dashboardPreviousLayout (null = nada guardado, [] = desktop
    // vazio de verdade) e o desktopEnabled em
    // dashboardPreviousDesktopEnabled; trocar de preset ou
    // reaplicar o mesmo NAO sobrescreve o guardado (reaplicar
    // sobrescreve edicao manual dos widgets, semantica de
    // seletor); "nenhum" restaura o guardado, nunca um padrao.
    // Os *Enabled abaixo sao aliases somente-leitura do dono
    // (compat: settings, IPC e nomes das frentes); nao persistem
    // e ninguem escreve neles -- quem muda preset e
    // setDashboardPreset, direto ou pelos wrappers set*Enabled.
    property string dashboardPreset: ""
    property var dashboardLayout: []
    property var dashboardPreviousLayout: null
    property bool dashboardPreviousDesktopEnabled: true
    readonly property var dashboardPresets: ["classico", "terminal",
                                             "musica", "minimal"]
    readonly property bool homeEnabled: dashboardPreset === "classico"
    readonly property bool dashClassicoEnabled: dashboardPreset === "classico"
    readonly property bool dashTerminalEnabled: dashboardPreset === "terminal"
    readonly property bool musicDashEnabled: dashboardPreset === "musica"
    readonly property bool dashMinimalEnabled: dashboardPreset === "minimal"
    // Layouts puros por preset (grade do Desktop.qml; referencia
    // 1920x1080 = 13x8 celulas). Classico e o layout da foto azul
    // (a antiga "tela inicial"): relogio gigante, sistema e fetch
    // a esquerda, cmatrix e player a direita, espectro embaixo no
    // centro; builder unico, uids canonicos dash-classico-* e
    // home-* legados na mesma geometria. Grade minima sa do
    // classico e 9x5; abaixo disso o espectro sobrepoe
    // (limitacao herdada da tela inicial).
    function _dashClassicoLayout(cols, rows, uids) {
        cols = Math.max(4, Math.round(cols) || 13)
        rows = Math.max(3, Math.round(rows) || 8)
        const leftW = Math.min(cols - 2, Math.max(2, Math.round(cols * 5 / 13)))
        const rightW = Math.max(2, Math.min(cols - leftW, Math.round(cols * 4 / 13)))
        const rightCol = cols - rightW
        const blockH = Math.max(1, Math.floor((rows - 2) / 3))
        const analyzerH = Math.max(1, Math.min(2, rows - blockH * 3))
        const cmatrixH = Math.min(rows - blockH, blockH + 1)
        const analyzerW = leftW
        const w = (uid, type, col, row, ww, hh, mode) => ({ uid: uid,
            type: type, col: col, row: row, w: ww, h: hh,
            style: "padrao", text: "", mode: mode || "" })
        return [
            w(uids[0], "clock", 0, 0, leftW, blockH),
            w(uids[1], "system", 0, blockH, leftW, blockH),
            w(uids[2], "system", 0, blockH * 2, leftW, blockH, "fetch"),
            w(uids[3], "cmatrix", rightCol, 0, rightW, cmatrixH),
            w(uids[4], "media", rightCol, cmatrixH, rightW, blockH),
            w(uids[5], "analyzer",
              Math.round((cols - analyzerW) / 2), rows - analyzerH,
              analyzerW, analyzerH)
        ]
    }
    function dashClassicoLayoutFor(cols, rows) {
        return _dashClassicoLayout(cols, rows,
            ["dash-classico-clock", "dash-classico-system", "dash-classico-fetch",
             "dash-classico-cmatrix", "dash-classico-media", "dash-classico-analyzer"])
    }
    function homeLayoutFor(cols, rows) {
        return _dashClassicoLayout(cols, rows,
            ["home-clock", "home-system", "home-fetch",
             "home-cmatrix", "home-media", "home-analyzer"])
    }
    // Terminal: tiling estilo tmux -- fetch e cmatrix em cima,
    // htop grande e pipes embaixo, tudo em estilo solido (janela
    // escura opaca) e fonte mono. Tiling cheio, sem buraco e sem
    // sobreposicao em qualquer grade (larguras somam cols e
    // alturas somam rows por construcao). Referencia 13x8:
    // fetch 5x3, cmatrix 8x3, htop 8x5, pipes 5x5.
    function dashTerminalLayoutFor(cols, rows) {
        cols = Math.max(4, Math.round(cols) || 13)
        rows = Math.max(3, Math.round(rows) || 8)
        const leftW = Math.max(2, Math.min(cols - 2,
                                           Math.round(cols * 5 / 13)))
        const htopW = Math.max(2, Math.min(cols - 2,
                                           Math.round(cols * 8 / 13)))
        const topH = Math.max(1, Math.min(rows - 1,
                                          Math.round(rows * 3 / 8)))
        const w = (uid, type, col, row, ww, hh, mode) => ({ uid: uid,
            type: type, col: col, row: row, w: ww, h: hh,
            style: "solido", text: "", mode: mode || "" })
        return [
            w("dash-terminal-fetch", "system", 0, 0, leftW, topH, "fetch"),
            w("dash-terminal-cmatrix", "cmatrix", leftW, 0,
              cols - leftW, topH),
            w("dash-terminal-htop", "system", 0, topH, htopW, rows - topH, "htop"),
            w("dash-terminal-pipes", "pipes", htopW, topH,
              cols - htopW, rows - topH)
        ]
    }
    // Musica: player com capa em destaque, espectro em faixa
    // larga embaixo e relogio no topo-direita. Nao ha widget de
    // letra no desktop (letra so no Player expandido), entao o
    // preset usa media/analyzer/clock existentes. Referencia
    // 13x8: media 8x5, relogio 5x2 (respiro abaixo dele) e
    // espectro 13x3; escala sem sobreposicao de 4x3 pra cima.
    function musicDashLayoutFor(cols, rows) {
        cols = Math.max(4, Math.round(cols) || 13)
        rows = Math.max(3, Math.round(rows) || 8)
        const analyzerH = rows >= 7 ? 3 : rows >= 5 ? 2 : 1
        const mainH = rows - analyzerH
        const mediaW = Math.max(2, Math.min(cols - 2,
                                            Math.round(cols * 8 / 13)))
        const clockH = mainH <= 3 ? mainH : 2
        const w = (uid, type, col, row, ww, hh) => ({ uid: uid, type: type,
            col: col, row: row, w: ww, h: hh, style: "padrao", text: "" })
        return [
            w("dash-musica-media", "media", 0, 0, mediaW, mainH),
            w("dash-musica-clock", "clock", mediaW, 0,
              cols - mediaW, clockH),
            w("dash-musica-analyzer", "analyzer", 0, mainH,
              cols, analyzerH)
        ]
    }
    // Minimalista: so relogio e clima, centralizados e com muito
    // respiro, feito pra print. Referencia 13x8: relogio 5x3
    // centrado na fileira 1, uma fileira vazia, clima 3x2
    // centrado na fileira 5; fileiras 0 e 7 e laterais vazias.
    // Widgets no estilo "minimalista" (transparente, sem card),
    // sem mexer no desktopStyle global do usuario.
    function dashMinimalLayoutFor(cols, rows) {
        cols = Math.max(4, Math.round(cols) || 13)
        rows = Math.max(3, Math.round(rows) || 8)
        const clockW = Math.max(3, Math.min(cols, Math.round(cols * 5 / 13)))
        const clockH = rows >= 7 ? 3 : 2
        const gap = rows >= clockH + 2 ? 1 : 0
        const weatherW = Math.max(2, Math.min(cols, Math.round(cols * 3 / 13)))
        const weatherH = Math.max(1, Math.min(2, rows - clockH - gap))
        const clockRow = Math.max(0,
            Math.floor((rows - clockH - gap - weatherH) / 2))
        const w = (uid, type, col, row, ww, hh) => ({ uid: uid, type: type,
            col: col, row: row, w: ww, h: hh, style: "minimalista", text: "" })
        return [
            w("dash-minimal-clock", "clock",
              Math.round((cols - clockW) / 2), clockRow, clockW, clockH),
            w("dash-minimal-weather", "weather",
              Math.round((cols - weatherW) / 2),
              clockRow + clockH + gap, weatherW, weatherH)
        ]
    }
    function dashboardLayoutFor(id, cols, rows) {
        if (id === "classico") return dashClassicoLayoutFor(cols, rows)
        if (id === "terminal") return dashTerminalLayoutFor(cols, rows)
        if (id === "musica") return musicDashLayoutFor(cols, rows)
        if (id === "minimal") return dashMinimalLayoutFor(cols, rows)
        return null
    }
    // O dono unico: toda troca de preset passa por aqui.
    // id "" = nenhum: restaura layout/desktopEnabled guardados
    // (sem guardado -- settings editado a mao -- mantem o layout
    // atual em vez de apagar os widgets do usuario).
    function setDashboardPreset(id, cols, rows) {
        if (id !== "" && dashboardPresets.indexOf(id) < 0) return
        if (id === "") {
            if (dashboardPreset === "") return
            if (Array.isArray(dashboardPreviousLayout))
                set("desktopWidgets",
                    cloneValue(dashboardPreviousLayout))
            set("desktopEnabled", dashboardPreviousDesktopEnabled)
            set("dashboardPreviousLayout", null)
            set("dashboardLayout", [])
            set("dashboardPreset", "")
            return
        }
        const layout = dashboardLayoutFor(id, cols, rows)
        if (dashboardPreset === "") {
            // Saindo do layout do usuario: e ele que fica guardado
            // pra volta. Troca entre presets e reaplicacao nao
            // tocam no guardado.
            set("dashboardPreviousLayout", cloneValue(desktopWidgets))
            set("dashboardPreviousDesktopEnabled", desktopEnabled)
        }
        set("dashboardLayout", layout)
        set("desktopWidgets", cloneValue(layout))
        set("desktopEnabled", true)
        set("dashboardPreset", id)
    }
    // Wrappers por preset (settings/IPC das frentes). Ligar troca
    // ou reaplica; desligar so limpa se o ativo for ele mesmo --
    // desligar um preset inativo nao restaura nada por cima do
    // ativo.
    function setDashClassicoEnabled(on, cols, rows) {
        if (on) setDashboardPreset("classico", cols, rows)
        else if (dashClassicoEnabled) setDashboardPreset("", cols, rows)
    }
    // "Tela inicial" e o nome antigo do Classico: mesmo preset,
    // mesmo dono (uids novos ao aplicar sao dash-classico-*).
    function setHomeEnabled(on, cols, rows) {
        setDashClassicoEnabled(on, cols, rows)
    }
    function setDashTerminalEnabled(on, cols, rows) {
        if (on) setDashboardPreset("terminal", cols, rows)
        else if (dashTerminalEnabled) setDashboardPreset("", cols, rows)
    }
    function setMusicDashEnabled(on, cols, rows) {
        if (on) setDashboardPreset("musica", cols, rows)
        else if (musicDashEnabled) setDashboardPreset("", cols, rows)
    }
    function setDashMinimalEnabled(on, cols, rows) {
        if (on) setDashboardPreset("minimal", cols, rows)
        else if (dashMinimalEnabled) setDashboardPreset("", cols, rows)
    }
    // Migracao das chaves antigas (home* da tela inicial e as
    // *Enabled/*Layout/*Previous* de cada frente isolada) pro
    // dono unico. Roda na carga inicial e em edicao externa do
    // settings.json: se o arquivo ainda nao tem dashboardPreset,
    // o preset legado ligado (na ordem classico, terminal,
    // musica, minimal) vira o ativo herdando layout guardado e
    // desktopEnabled guardado dele -- no Terminal com tela
    // inicial por baixo, o guardado e o pre-home, nao o layout
    // da home. Com dashboardPreset presente (mesmo ""), chave
    // legada e inerte: o config-save.py preserva chaves
    // desconhecidas no arquivo, entao ela pode ficar la sem
    // ressuscitar preset. Preset invalido (edicao a mao) vira "".
    function migrateDashboardPreset(c) {
        const legacyKeys = ["homeEnabled", "homeLayout",
            "homePreviousLayout", "homePreviousDesktopEnabled",
            "dashTerminalEnabled", "dashTerminalLayout",
            "dashTerminalPreviousLayout",
            "dashTerminalPreviousDesktopEnabled",
            "dashTerminalPreviousHomeEnabled",
            "musicDashEnabled", "musicDashLayout",
            "musicDashPreviousLayout",
            "musicDashPreviousDesktopEnabled",
            "dashMinimalEnabled", "dashMinimalLayout",
            "dashMinimalPreviousLayout",
            "dashMinimalPreviousDesktopEnabled"]
        let hasLegacy = false
        for (const k of legacyKeys)
            if (c[k] !== undefined) { hasLegacy = true; break }
        let changed = false
        if (c.dashboardPreset === undefined && hasLegacy) {
            const pick = (id, layout, prev, prevDesktop) => {
                root.dashboardPreset = id
                root.dashboardLayout = Array.isArray(layout) ? layout : []
                root.dashboardPreviousLayout =
                    Array.isArray(prev) ? prev : null
                root.dashboardPreviousDesktopEnabled =
                    prevDesktop !== false
            }
            if (c.homeEnabled)
                pick("classico", c.homeLayout, c.homePreviousLayout,
                     c.homePreviousDesktopEnabled)
            else if (c.dashTerminalEnabled
                    && c.dashTerminalPreviousHomeEnabled
                    && Array.isArray(c.homePreviousLayout))
                pick("terminal", c.dashTerminalLayout,
                     c.homePreviousLayout,
                     c.homePreviousDesktopEnabled)
            else if (c.dashTerminalEnabled)
                pick("terminal", c.dashTerminalLayout,
                     c.dashTerminalPreviousLayout,
                     c.dashTerminalPreviousDesktopEnabled)
            else if (c.musicDashEnabled)
                pick("musica", c.musicDashLayout,
                     c.musicDashPreviousLayout,
                     c.musicDashPreviousDesktopEnabled)
            else if (c.dashMinimalEnabled)
                pick("minimal", c.dashMinimalLayout,
                     c.dashMinimalPreviousLayout,
                     c.dashMinimalPreviousDesktopEnabled)
            else
                // Arquivo legado sem nenhum ligado (ex.: backup
                // antigo importado com a shell viva): nenhum.
                pick("", [], null, true)
            changed = true
        }
        if (root.dashboardPreset !== ""
                && root.dashboardPresets.indexOf(root.dashboardPreset) < 0) {
            root.dashboardPreset = ""
            changed = true
        }
        if (hasLegacy || changed) {
            const next = {}
            for (const k in root.data)
                if (legacyKeys.indexOf(k) < 0) next[k] = root.data[k]
            if (changed) {
                next.dashboardPreset = root.dashboardPreset
                next.dashboardLayout = root.dashboardLayout
                next.dashboardPreviousLayout =
                    root.dashboardPreviousLayout
                next.dashboardPreviousDesktopEnabled =
                    root.dashboardPreviousDesktopEnabled
            }
            root.data = next
        }
        if (changed) saveTimer.restart()
    }
    // Widget cmatrix: cor (tema|verde), velocidade, densidade, tamanho
    property string cmatrixColor: "tema"
    property real cmatrixSpeed: 1.0
    property real cmatrixDensity: 0.75
    property int cmatrixSize: 14
    // Widget pipes: velocidade e densidade dos canos
    property real pipesSpeed: 1.0
    property real pipesDensity: 0.5
    property bool notificationsEnabled: false
    property string notifPosition: "top-right"
    property int notifTimeout: 6
    property string clockFormat: "24"
    property bool clockShowDate: false
    property bool clockShowSeconds: false
    property bool dnd: false
    // Bateria: sem bateria real nao ha icone (desktop sem nada
    // conectado nao mostra 0% fantasma). batteryBarChoice "auto"
    // = notebook se houver, senao o dispositivo de menor carga;
    // id de dispositivo = a pessoa escolheu monitorar aquele.
    property bool batteryShowDevices: true
    property bool batteryShowPercent: true
    property bool batteryLowAlerts: true
    property string batteryBarChoice: "auto"
    // Sons da shell (services/Sounds.qml): perfil silencioso nao
    // carrega nem o modulo de audio; essencial e o padrao de
    // fabrica; expressivo soma painel, workspace e toggle.
    // Volume proprio com teto rigido no servico: subir a musica
    // nao sobe o clique na mesma proporcao.
    property string soundProfile: "essencial"
    property int soundVolume: 60
    property bool soundCatNotifications: true
    property bool soundCatAlerts: true
    property bool soundCatSystem: true
    property bool soundCatInterface: true
    property bool soundFullscreenMute: true
    // Cidade do clima (painel + widget); idioma segue Config.language.
    // Sem cidade fixa: vazio = estado honesto pedindo cidade,
    // sem geolocalizacao inventada.
    property string weatherCity: ""
    property string animationStyle: "suave"
    // Perfis de contexto (services/ContextProfiles.qml): name ""
    // usa o nome padrao traduzido do id na UI. contextPrevious e o
    // snapshot pra restaurar ao sair; null = nenhum perfil ativo.
    property var contextProfiles: [
        { id: "trabalho", name: "", dnd: true, caffeine: true,
          analyzer: false, dock: false, desktop: false,
          animations: "manter", wallpaper: "", timerMinutes: 0 },
        { id: "pessoal", name: "", dnd: false, caffeine: false,
          analyzer: true, dock: false, desktop: true,
          animations: "manter", wallpaper: "", timerMinutes: 0 },
        { id: "jogos", name: "", dnd: true, caffeine: true,
          analyzer: false, dock: false, desktop: false,
          animations: "desligada", wallpaper: "", timerMinutes: 0 },
        { id: "dormir", name: "", dnd: true, caffeine: false,
          analyzer: false, dock: false, desktop: false,
          animations: "desligada", wallpaper: "", timerMinutes: 0 } ]
    property string contextActive: ""
    property var contextPrevious: null
    // Atalhos globais da Sirius (scripts/keybinds.py gera o arquivo
    // do Hyprland; conflito nao e aplicado, salvo substituicao
    // confirmada em keybindOverrides: unbind reversivel da antiga).
    readonly property var defaultKeybinds: ({ launcher: "SUPER+SPACE",
        overview: "SUPER+TAB", panel: "SUPER+SHIFT+SPACE",
        notifications: "SUPER+SHIFT+N", settings: "SUPER+SHIFT+X",
        binds: "SUPER+H", lock: "SUPER+L",
        caffeine: "SUPER+SHIFT+C", dock: "SUPER+SHIFT+D",
        analyzer: "SUPER+SHIFT+A", tasks: "CTRL+SHIFT+ESCAPE",
        captureFull: "PRINT", captureRegion: "SUPER+CTRL+P",
        captureWindow: "SUPER+SHIFT+PRINT", captureAnnotate: "SUPER+SHIFT+P",
        captureRecord: "SUPER+SHIFT+R", wallpaper: "SUPER+W",
        player: "SUPER+SHIFT+M", clipboard: "SUPER+SHIFT+V",
        playPause: "XF86AUDIOPLAY",
        nextTrack: "XF86AUDIONEXT", prevTrack: "XF86AUDIOPREV" })
    property var keybinds: defaultKeybinds
    // settings.json antigo nao tem acao nova (ex.: binds/Super+H):
    // a chave ausente nasce com o padrao, igual ao keybinds.py.
    // Combo limpo de proposito ("") continua limpo: a chave existe.
    function withKeybindDefaults(stored) {
        const next = {}
        for (const k in defaultKeybinds) next[k] = defaultKeybinds[k]
        if (stored) for (const k in stored) next[k] = stored[k]
        return next
    }
    property bool searchFilesEnabled: true
    property bool searchWebEnabled: true
    property var keybindOverrides: ({})
    function setKeybind(id, combo) {
        const next = {}; for (const k in keybinds) next[k] = keybinds[k]
        next[id] = combo; set("keybinds", next); keybindApplyTimer.restart()
        // Trocar o combo apos substituir restaura a antiga sozinho:
        // override velho nao pode reativar num combo diferente.
        const ov = (keybindOverrides || {})[id]
        if (ov && ov.combo !== combo) clearKeybindOverride(id)
    }
    function setKeybindOverride(id, combo, oldAction) {
        const next = {}; for (const k in keybindOverrides) next[k] = keybindOverrides[k]
        next[id] = { combo: combo, old: oldAction }
        set("keybindOverrides", next); keybindApplyTimer.restart()
    }
    function clearKeybindOverride(id) {
        if (!(keybindOverrides || {})[id]) return
        const next = {}; for (const k in keybindOverrides) next[k] = keybindOverrides[k]
        delete next[id]; set("keybindOverrides", next)
        keybindApplyTimer.restart()
    }
    Timer { id: keybindApplyTimer; interval: 550
        onTriggered: Quickshell.execDetached(["python3",
            Quickshell.shellDir + "/scripts/keybinds.py", "apply"]) }
    property var widgets: ({})
    // Migracao unica do menu de inicio: settings antigos gravavam
    // logo -> launcher e venciam o padrao novo. Depois da migracao,
    // se a pessoa escolher launcher de novo, a escolha fica.
    property bool startMenuLogoMigrated: false
    function migrateLegacyLogoAction() {
        if (startMenuLogoMigrated) return
        const logo = (widgets || {}).logo || {}
        const actions = logo.actions || {}
        if (actions.left === "launcher") {
            const next = cloneValue(widgets || {})
            next.logo = next.logo || {}
            next.logo.actions = next.logo.actions || {}
            next.logo.actions.left = "startmenu"
            set("widgets", next)
        }
        set("startMenuLogoMigrated", true)
    }
    property var data: ({})
    property bool loaded: false
    onLoadedChanged: if (loaded) { migrateDockStyle(); migrateLegacyLogoAction();
        migrateOptionalSections(); migrateSystemWidgetModes() }
    // Settings antigo (sem as chaves novas) ja usava as secoes
    // abertas: migra ligado. Arquivo vazio/novo fica desligado.
    function migrateOptionalSections() {
        const hadSettings = data && Object.keys(data).length > 0
        // Grava sempre na primeira vez: sem gravar, o proximo
        // load ja teria settings e migraria ligado sozinho.
        if (data.musicSectionEnabled === undefined)
            set("musicSectionEnabled", hadSettings)
        if (data.gamesSectionEnabled === undefined)
            set("gamesSectionEnabled", hadSettings)
    }
    // Widgets fetch/htop antigos viram widget Sistema com modo
    // (tiles|fetch|htop), mesmo visual e mesma geometria.
    function migrateSystemWidgetModes() {
        const fix = list => {
            if (!Array.isArray(list)) return null
            let changed = false
            const next = list.map(w => {
                if (w && (w.type === "fetch" || w.type === "htop")) {
                    changed = true
                    const copy = {}; for (const k in w) copy[k] = w[k]
                    copy.mode = w.type; copy.type = "system"
                    return copy
                }
                return w
            })
            return changed ? next : null
        }
        const a = fix(desktopWidgets); if (a) set("desktopWidgets", a)
        const b = fix(dashboardLayout); if (b) set("dashboardLayout", b)
        const c = fix(dashboardPreviousLayout)
        if (c) set("dashboardPreviousLayout", c)
    }
    property var lastSaved: null
    // Ultimo conteudo visto NO DISCO. E a base do merge de edicao
    // externa: comparar com lastSaved (ultima gravacao nossa) fazia
    // "voltar ao valor antigo" parecer "nada mudou" e a UI divergia
    // do arquivo em silencio (auditoria 2026-12-29, item 5).
    property var lastFileData: null
    // Payloads das nossas gravacoes ainda sem eco do FileView, pra
    // reconhecer a propria escrita e nao atropelar mudanca local
    // mais nova (slider) com o valor que acabamos de gravar.
    property var ownWrites: []
    property string saveError: ""
    function sameValue(a, b) { return JSON.stringify(a) === JSON.stringify(b) }
    function cloneValue(v) {
        return v === undefined ? undefined : JSON.parse(JSON.stringify(v))
    }
    // O conteudo do disco e eco de uma gravacao nossa? config-save.py
    // mescla o payload no arquivo, entao o eco pode ter chaves a mais
    // (desconhecidas preservadas): basta toda chave do payload bater.
    // Indice do payload que este conteudo ecoa, ou -1. So os payloads
    // ate ele sao descartados: uma gravacao mais nova pode ja estar
    // na fila e o eco dela ainda vai chegar.
    function ownEchoIndex(c) {
        for (let i = 0; i < root.ownWrites.length; i++) {
            let sent = null
            try { sent = JSON.parse(root.ownWrites[i]) } catch (e) { continue }
            let echo = true
            for (const k in sent)
                if (!root.sameValue(c[k], sent[k])) { echo = false; break }
            if (echo) return i
        }
        return -1
    }
    function isOwnValue(key, value) {
        for (const payload of root.ownWrites) {
            try {
                const sent = JSON.parse(payload)
                if (root.sameValue(sent[key], value)) return true
            } catch (e) {}
        }
        return false
    }
    readonly property var knownKeys: ["language","welcomeDone","wallpaper","wallpaperShader","wallpaperAnimated","wallpaperFps","wallpaperReactive","wallpaperIntensity","wallpaperDir","wallpaperRecentDirs","scheme","mode","themeSource","themePreset",
                    "profileDisplayName","profileAvatarPath","profileAvatarMode","profileAvatarLogo","customColors","barPosition","barThickness","barMargin","barSideMargin",
                    "barSpacing","capsuleRadius","capsuleOpacity","barStyle","barStyleSettings","logoPath","logoDistro",
                    "logoColorMode","logoColor","logoRandomColor",
                    "widgetVisibility","widgetOrder","barLayout","barLayoutsByScreen","barAutohide","barAutohideDelay","barWidthPercent","barAlign","dockEnabled","pinned","dockStyle","dockStyleSettings","panelOpacity","panelRadius","menuPositions",
                    "panelBlur","surfaceTone","panelGlass","panelMaterial","panelBlurScope","fontFamily","fontScale","analyzerEnabled",
                    "analyzerColorMode","analyzerColors","analyzerWidth","analyzerMeters",
                    "analyzerStyle","analyzerModulesLeft","analyzerModulesRight","analyzerDemo",
                    "analyzerFps","analyzerBands","analyzerSmoothing","analyzerPeakHold","analyzerScale",
                    "analyzerGain","analyzerAgc","analyzerHonest","analyzerBackground","analyzerBgOpacity",
                    "analyzerLowFreq","analyzerHighFreq",
                    "desktopEnabled","desktopGridShow","desktopStyle","desktopWidgets","dashboardPreset","dashboardLayout","dashboardPreviousLayout","dashboardPreviousDesktopEnabled","cmatrixColor","cmatrixSpeed","cmatrixDensity","cmatrixSize","pipesSpeed","pipesDensity","notificationsEnabled","notifPosition","notifTimeout","clockFormat","clockShowDate","clockShowSeconds","dnd","batteryShowDevices","batteryShowPercent","batteryLowAlerts","batteryBarChoice","soundProfile","soundVolume","soundCatNotifications","soundCatAlerts","soundCatSystem","soundCatInterface","soundFullscreenMute","weatherCity","animationStyle","contextProfiles","contextActive","contextPrevious","keybinds","keybindOverrides","searchFilesEnabled","searchWebEnabled","widgets","startMenuLogoMigrated","sysAppsOpacity","sysAppsOpacityInactive","sysBlurEnabled","sysBlurSize","sysBlurPasses","sysBlurVariant","sysBlurNoise","sysBlurContrast","sysBlurBrightness","sysBlurVibrancy","sysBlurVibrancyDarkness","sysBlurIgnoreAlpha","sysBlurXray","sysBlurPopups","sysBlurSpecial","sysBlurProportional","sysShadows","sysBorderMode","sysBorderSize","sysBorderGradient","sysBorderColor","captureDir","captureCopy","captureAnnotate","captureFlash","captureSound","captureFormat","captureRecordAudio","sysAppOpacity","sysTermShell","sysTermFont","sysTermFontSize","sysTermOpacity","sysTermBlur","sysTermCursor","sysTermPadding","sysZshAutosuggestions","sysZshSyntax","sysZshStarship","sysZshFzf","sysTermTheme","sysTermLigatures","sysTermCursorTrail","sysTermCursorBlink","sysTermLineHeight","sysTermTabBar","sysTermDecorations","sysTermScrollback","sysTermBell","sysTermCopySelect","sysStarshipPreset","sysFastfetchArt","sysFastfetchColor","sysFastfetchRandom","sysZshPlugins","sysFishPlugins","sysTermEmulator","sysGtkTheme","sysIconTheme","sysCursorTheme","sysFirefoxDynamic","sysZenDynamic","sysChromiumDynamic","sysSpicetifyScheme","sysSpicetifyTheme","sysSpicetifyFollow","sysSpicetifyStyle","sysSpicetifyCorners","sysSpicetifyFont","sysSpicetifyHideExtras","sysDefaultBrowser","sysDefaultTerminal","sysDefaultFiles","sysDefaultEditor","sysDefaultPlayer","sysDefaultImage","sysMonoFont","sysNvimTransparent","sysDaw","musicSectionEnabled","gamesSectionEnabled","sysSampleRate","sysQuantum","sysHyprAnimations","sysTearing","sysPerfProfile","sysMonitorMode","sysMonitorScale","sysMonitorTransform","sysNightLight","sysNightTemp","sysKeyboardLayout","sysKeyboardVariant","sysKeyboardSecondary","sysKeyboardSwitch","sysKeyboardRepeatRate","sysKeyboardRepeatDelay","sysKeyboardNumlock","sysKeyboardResolveBinds","sysKeyboardCaps","sysKeyboardCompose","lockOsdEnabled","playerEnabled","shelfEnabled","playerTrackOsd","gameModeEnabled","gameDnd","gameCaffeine","gameReduceAnimations","gameAnalyzerOff","gameUseGamemode","gameUseMangohud","gameUseGamescope","gameHudPreset","gameFpsLimit","gameGamescopeWidth","gameGamescopeHeight","gameGamescopeRefresh","gameGpuProfile","gameCpuGovernor","gameLaunchOptions"]
    // Atribuicoes diretas de outros modulos (Config.dnd = !Config.dnd,
    // Panel/Bar) tambem persistem, nao so Config.set.
    function persistDirect(key, value) {
        if (!loaded) return
        if (JSON.stringify(data[key]) === JSON.stringify(value)) return
        const next = {}; for (const k in data) next[k] = data[k]
        next[key] = value; data = next; saveTimer.restart()
    }
    onDndChanged: persistDirect("dnd", dnd)
    onNotificationsEnabledChanged: persistDirect("notificationsEnabled", notificationsEnabled)
    onDockEnabledChanged: persistDirect("dockEnabled", dockEnabled)
    onAnalyzerEnabledChanged: persistDirect("analyzerEnabled", analyzerEnabled)
    onLogoDistroChanged: persistDirect("logoDistro", logoDistro)
    onLogoPathChanged: persistDirect("logoPath", logoPath)

    // Ajustes por instancia de widget da barra (pagina de
    // ajustes na lista de widgets): widgets[id] = { actions,
    // opts }. Sem ajuste gravado vale o padrao de sempre;
    // duplicada herda do tipo ate ganhar ajuste proprio.
    // Modelo puro em widgetopts.js.
    function actionFor(widget, gesture) {
        return WidgetOpts.resolveAction(widgets, widget, gesture)
    }
    function storedAction(widget, gesture) {
        return WidgetOpts.storedAction(widgets, widget, gesture)
    }
    function defaultAction(widget, gesture) {
        return WidgetOpts.defaultAction(widget, gesture)
    }
    function widgetOpts(widget) {
        return WidgetOpts.optsOf(widgets, widget)
    }
    function widgetOpt(widget, key, fallback) {
        return WidgetOpts.opt(widgets, widget, key, fallback)
    }
    function setWidgetOpt(widget, key, value) {
        const next = cloneValue(widgets || {})
        next[widget] = next[widget] || {}
        next[widget].opts = next[widget].opts || {}
        if (value === undefined) delete next[widget].opts[key]
        else next[widget].opts[key] = value
        set("widgets", next)
    }
    function setWidgetAction(widget, gesture, action) {
        const next = cloneValue(widgets || {})
        next[widget] = next[widget] || {}
        next[widget].actions = next[widget].actions || {}
        if (!action) delete next[widget].actions[gesture]
        else next[widget].actions[gesture] = action
        set("widgets", next)
    }
    function resetWidgetSettings(widget) {
        if (!(widgets || {})[widget]) return
        const next = cloneValue(widgets || {})
        delete next[widget]
        set("widgets", next)
    }
    // Alguma instancia visivel deste tipo em algum layout?
    // Coletores (rede, bluetooth) so rodam com widget na barra.
    function barTypeVisible(type) {
        const layouts = [layoutFor("")]
        for (const name in barLayoutsByScreen)
            layouts.push(layoutFor(name))
        for (const layout of layouts)
            for (const zone of ["left", "center", "right"])
                for (const e of layout[zone])
                    if (e.type === type && widgetVisible(e.id))
                        return true
        return false
    }
    function anyWidgetOpt(type, key) {
        const layouts = [layoutFor("")]
        for (const name in barLayoutsByScreen)
            layouts.push(layoutFor(name))
        for (const layout of layouts)
            for (const zone of ["left", "center", "right"])
                for (const e of layout[zone])
                    if (e.type === type && widgetVisible(e.id)
                            && widgetOpt(e.id, key, false))
                        return true
        return false
    }
    function actionName(id) {
        const names = { "": I18n.tr("Padrão"),
            none: I18n.tr("Nada"),
            startmenu: I18n.tr("Menu de início"),
            launcher: I18n.tr("Launcher"),
            overview: I18n.tr("Visão geral"),
            settings: I18n.tr("Configurações"),
            notifications: I18n.tr("Notificações"),
            powermenu: I18n.tr("Energia"),
            player: I18n.tr("Player"),
            "play-pause": I18n.tr("Tocar/pausar"),
            next: I18n.tr("Próxima faixa"),
            previous: I18n.tr("Faixa anterior"),
            mute: I18n.tr("Silenciar"),
            "volume-up": I18n.tr("Volume +"),
            "volume-down": I18n.tr("Volume −"),
            "workspace-next": I18n.tr("Próximo workspace"),
            "workspace-prev": I18n.tr("Workspace anterior"),
            caffeine: I18n.tr("Cafeína"),
            dnd: I18n.tr("Não perturbe"),
            "toggle-wifi": I18n.tr("Ligar/desligar Wi-Fi"),
            "toggle-bluetooth": I18n.tr("Ligar/desligar Bluetooth"),
            "menu-system": I18n.tr("Menu de sistema"),
            "menu-network": I18n.tr("Menu de rede"),
            "menu-bluetooth": I18n.tr("Menu de Bluetooth"),
            "menu-audio": I18n.tr("Menu de áudio"),
            "menu-battery": I18n.tr("Menu de bateria"),
            "menu-clipboard": I18n.tr("Menu de clipboard"),
            "menu-privacy": I18n.tr("Menu de privacidade"),
            "menu-clock": I18n.tr("Calendário"),
            "controlcenter-media": I18n.tr("Menu de mídia"),
            tasks: I18n.tr("Gerenciador de tarefas"),
            wallpaper: I18n.tr("Wallpaper"),
            "capture-region": I18n.tr("Capturar região"),
            "capture-record": I18n.tr("Gravação de tela"),
            clipboard: I18n.tr("Copiar último item"),
            lock: I18n.tr("Bloquear"),
            "run-command": I18n.tr("Comando próprio") }
        return names[id] || id }
    function actionIdsFor(gesture) {
        return [""].concat(gesture.indexOf("scroll") === 0
            ? WidgetOpts.SCROLL_ACTIONS : WidgetOpts.ACTIONS) }
    function widgetVisible(name) { return widgetVisibility[name] !== false }
    function setWidgetVisible(name, on) {
        const next = {}; for (const k in widgetVisibility) next[k] = widgetVisibility[k]
        next[name] = on; set("widgetVisibility", next)
    }

    // Ordem salva antiga nao pode esconder widget novo (bluetooth,
    // recording): o que falta entra na posicao padrao, sem mexer
    // na ordem que o usuario ja tinha. Layout legado migra pro
    // formato Lego (v2) com os mesmos widgets na mesma ordem:
    // nada muda visualmente ate a pessoa mexer.
    function normalizeWidgetOrder() {
        const next = BarLayout.normalize(barLayout, widgetOrder)
        if (JSON.stringify(next) !== JSON.stringify(barLayout))
            set("barLayout", next)
        else barLayout = next
        const rightIds = next.right.map(e => e.id)
        if (JSON.stringify(widgetOrder) !== JSON.stringify(rightIds))
            set("widgetOrder", rightIds)
        const byScreen = {}
        let changed = false
        for (const name in barLayoutsByScreen) {
            byScreen[name] = BarLayout.normalize(
                barLayoutsByScreen[name])
            if (JSON.stringify(byScreen[name])
                    !== JSON.stringify(barLayoutsByScreen[name]))
                changed = true
        }
        if (changed) set("barLayoutsByScreen", byScreen)
    }
    // Layout efetivo de um monitor: o proprio, se houver; senao o
    // geral. screenName vazio = geral (configuracoes sem monitor
    // escolhido, ou um monitor so).
    function layoutFor(screenName) {
        if (screenName && barLayoutsByScreen
                && barLayoutsByScreen[screenName])
            return BarLayout.normalize(barLayoutsByScreen[screenName])
        return BarLayout.normalize(barLayout, widgetOrder)
    }
    function hasScreenLayout(screenName) {
        return !!(screenName && barLayoutsByScreen
            && barLayoutsByScreen[screenName])
    }
    function setBarLayout(layout, screenName) {
        const next = BarLayout.normalize(layout)
        if (screenName) {
            const all = {}
            for (const k in barLayoutsByScreen)
                all[k] = barLayoutsByScreen[k]
            all[screenName] = next
            set("barLayoutsByScreen", all)
            return
        }
        set("barLayout", next)
        set("widgetOrder", next.right.map(e => e.id))
    }
    function clearScreenLayout(screenName) {
        if (!hasScreenLayout(screenName)) return
        const all = {}
        for (const k in barLayoutsByScreen)
            if (k !== screenName) all[k] = barLayoutsByScreen[k]
        set("barLayoutsByScreen", all)
    }
    function moveWidget(name, dir, screenName) {
        setBarLayout(BarLayout.moveBy(layoutFor(screenName), name, dir),
            screenName)
    }
    function moveWidgetTo(name, zone, index, screenName) {
        setBarLayout(BarLayout.move(layoutFor(screenName), name,
            zone, index), screenName)
    }
    function moveWidgetFlat(name, steps, screenName) {
        setBarLayout(BarLayout.flatMove(layoutFor(screenName),
            name, steps), screenName)
    }
    function moveWidgetZone(name, zone, screenName) {
        setBarLayout(BarLayout.moveToZone(layoutFor(screenName),
            name, zone), screenName)
    }
    function duplicateWidget(name, screenName) {
        const before = {}
        const layout = layoutFor(screenName)
        for (const zone of ["left", "center", "right"])
            for (const e of layout[zone]) before[e.id] = true
        const next = BarLayout.duplicate(layout, name)
        setBarLayout(next, screenName)
        // A copia nasce com os ajustes e acoes da original,
        // gravados no id dela: mexer numa nao mexe na outra.
        for (const zone of ["left", "center", "right"])
            for (const e of next[zone])
                if (!before[e.id] && (widgets || {})[name]) {
                    const all = cloneValue(widgets || {})
                    all[e.id] = cloneValue(widgets[name])
                    set("widgets", all)
                }
    }
    function addWidget(type, zone, screenName) {
        setBarLayout(BarLayout.add(layoutFor(screenName), type, zone),
            screenName)
    }
    function removeWidget(name, screenName) {
        setBarLayout(BarLayout.remove(layoutFor(screenName), name),
            screenName)
    }
    function setWidgetEntry(name, patch, screenName) {
        setBarLayout(BarLayout.setEntry(layoutFor(screenName),
            name, patch), screenName)
    }
    function resetBarLayout(screenName) {
        if (screenName) { clearScreenLayout(screenName); return }
        setBarLayout(BarLayout.defaults())
    }
    function setCustomColor(key, value) {
        const next = {}; for (const k in customColors) next[k] = customColors[k]
        next[key] = value; set("customColors", next)
    }
    function setAnalyzerColor(key, value) {
        const next = {}; for (const k in analyzerColors) next[k] = analyzerColors[k]
        next[key] = value; set("analyzerColors", next)
    }
    function set(key, value) {
        if (root[key] !== undefined) root[key] = value
        const next = {}; for (const k in data) next[k] = data[k]
        next[key] = value; data = next; saveTimer.restart()
    }
    Timer {
        id: saveTimer; interval: 250
        onTriggered: root.flushSave()
    }
    // Gravacao serializada: um processo so (scripts/config-save.py,
    // lock + tmp unico + replace atomico + backup). Mudanca durante
    // a gravacao marca saveAgain e regrava o estado mais novo.
    property bool saveAgain: false
    property bool resetting: false
    function flushSave() {
        if (root.resetting) return
        if (saveProc.running) { saveAgain = true; return }
        root.lastSaved = root.cloneValue(root.data)
        const payload = JSON.stringify(root.data)
        root.ownWrites = root.ownWrites.concat([payload]).slice(-16)
        saveProc.pendingPayload = payload
        saveProc.running = true
    }
    Process {
        id: saveProc
        property string pendingPayload: ""
        property string sentPayload: ""
        command: ["python3", Quickshell.shellDir + "/scripts/config-save.py"]
        stdinEnabled: true
        onStarted: { sentPayload = pendingPayload; write(pendingPayload)
            pendingPayload = ""; stdinEnabled = false }
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch (e) {}
            if (r.recovered) {
                // Aviso honesto por tipo: sem .bak bom nao dizer
                // que restaurou backup (revisao Claude v3).
                root.saveError = r.recoveredKind === "corrupt-no-backup"
                    ? I18n.tr("A configuração estava corrompida e não havia backup bom: isolei o arquivo e comecei dos padrões.")
                    : r.recoveredKind === "missing-backup"
                    ? I18n.tr("As configurações sumiram: restaurei o último backup bom.")
                    : I18n.tr("A configuração estava corrompida: isolei o arquivo e restaurei o último backup bom.")
                Quickshell.execDetached(["notify-send", "Sirius Shell", root.saveError])
            } else if (r.ok) root.saveError = ""
        } }
        onExited: (code, status) => {
            stdinEnabled = true
            if (code !== 0) {
                // Gravacao falhou: o payload nao vai ecoar; tira da
                // fila pra uma edicao externa igual nao ser ignorada.
                const q = root.ownWrites.slice()
                const i = q.indexOf(sentPayload)
                if (i >= 0) q.splice(i, 1)
                root.ownWrites = q
                root.saveError = I18n.tr("Não consegui salvar a configuração.")
                Quickshell.execDetached(["notify-send", "Sirius Shell", root.saveError])
            }
            if (root.resetting) { resetProc.running = true; return }
            if (root.saveAgain) { root.saveAgain = false; root.flushSave() }
        }
    }
    // Restaurar padroes de verdade: apaga settings.json E o .bak
    // (apagar so o settings trazia as preferencias de volta do
    // backup) e recarrega a shell nos valores padrao.
    function resetToDefaults() {
        if (root.resetting) return
        root.resetting = true
        saveTimer.stop(); root.saveAgain = false
        root.data = {}; root.lastSaved = {}
        root.lastFileData = null; root.ownWrites = []
        if (!saveProc.running) resetProc.running = true
        // se uma gravacao esta em voo, o onExited dela dispara o reset
    }
    Process {
        id: resetProc
        command: ["python3", Quickshell.shellDir + "/scripts/config-save.py", "--reset"]
        onExited: (code, status) => Quickshell.reload()
    }
    FileView {
        path: Quickshell.shellDir + "/config/settings.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const raw = text()
            if (!raw || raw.trim() === "") {
                if (!root.loaded) {
                    // Arquivo ainda nao existe/vazio (primeira
                    // execucao): loaded=true pra mudanca direta nao
                    // se perder.
                    root.data = {}; root.lastFileData = {}
                    root.loaded = true
                } else if (!root.resetting) {
                    // Esvaziado por fora com a shell viva: nao divergir
                    // em silencio; regrava o estado atual (o
                    // config-save.py isola/restaura se precisar).
                    root.saveError = I18n.tr("A configuração estava corrompida: isolando o arquivo…")
                    saveTimer.restart()
                }
                return
            }
            try {
                const c = JSON.parse(raw)
                const keys = root.knownKeys
                if (!root.loaded) {
                    root.data = c
                    root.lastFileData = root.cloneValue(c)
                    for (const k of keys) if (c[k] !== undefined) root[k] = c[k]
                    root.keybinds = root.withKeybindDefaults(c.keybinds)
                    root.migrateDashboardPreset(c)
                    root.loaded = true
                    root.normalizeWidgetOrder()
                } else if (root.ownEchoIndex(c) >= 0) {
                    // Eco da nossa gravacao: so atualiza a base do
                    // disco. Mudanca local mais nova (slider) fica;
                    // o saveTimer dela grava por cima depois.
                    root.lastFileData = root.cloneValue(c)
                    root.ownWrites = root.ownWrites.slice(
                        root.ownEchoIndex(c) + 1)
                } else {
                    // Estado novo no disco (edicao externa ou backup
                    // importado). Merge de tres vias por chave, com
                    // base = ultimo conteudo visto no disco:
                    // - chave que o disco nao mudou: vale o local
                    //   (pendente nao e atropelado);
                    // - chave que o disco mudou: vale o disco, mesmo
                    //   voltando a um valor antigo e mesmo contra
                    //   mudanca local pendente -- mas conflito avisa,
                    //   nunca diverge em silencio;
                    // - valor igual ao de uma gravacao nossa ainda
                    //   sem eco: e a nossa escrita, pendente vence.
                    const base = root.lastFileData || {}
                    const next = {}; for (const k in root.data) next[k] = root.data[k]
                    const conflicts = []
                    const allKeys = {}
                    for (const k of keys) allKeys[k] = true
                    for (const k in c) allKeys[k] = true
                    for (const k in base) allKeys[k] = true
                    for (const k in allKeys) {
                        if (root.sameValue(c[k], base[k])) continue
                        if (c[k] === undefined) {
                            // Chave removida por fora: sai do data pra
                            // proxima gravacao nao ressuscitar. A
                            // propriedade volta ao padrao no reload.
                            delete next[k]; continue
                        }
                        if (root.sameValue(root.data[k], c[k])) {
                            next[k] = root.cloneValue(c[k]); continue
                        }
                        if (root.isOwnValue(k, c[k])) continue
                        if (!root.sameValue(root.data[k], base[k]))
                            conflicts.push(k)
                        if (keys.indexOf(k) >= 0) root[k] = k === "keybinds"
                            ? root.withKeybindDefaults(c[k]) : c[k]
                        next[k] = root.cloneValue(c[k])
                    }
                    root.data = next
                    root.migrateDashboardPreset(c)
                    root.lastFileData = root.cloneValue(c)
                    // Disco avancou alem das nossas gravacoes: payload
                    // antigo nao pode mascarar edicao externa futura
                    // que volte a um valor que ja gravamos um dia.
                    // Excecao: gravacao em voo agora mesmo -- o eco
                    // dela ainda vem e nao pode reverter esta edicao.
                    root.ownWrites = saveProc.running
                        ? [saveProc.sentPayload] : []
                    if (saveProc.running) root.saveAgain = true
                    if (conflicts.length > 0) {
                        root.saveError = I18n.tr("O settings.json mudou por fora e venceu uma mudança ainda não salva: ")
                            + conflicts.join(", ")
                        Quickshell.execDetached(["notify-send",
                            "Sirius Shell", root.saveError])
                    }
                }
            } catch(e) {
                // Corrompido: avisa, segue com o que tem em memoria e
                // forca gravacao -- config-save.py isola o arquivo
                // ruim e recria um novo em vez de falhar pra sempre.
                console.warn("Config:", e)
                // Ainda nao sabe se ha backup bom: aviso neutro ate
                // o config-save.py responder com o tipo de recuperacao.
                root.saveError = I18n.tr("A configuração estava corrompida: isolando o arquivo…")
                if (!root.loaded) { root.data = {}; root.loaded = true }
                saveTimer.restart()
            }
        }
        onLoadFailed: error => {
            if (!root.loaded) {
                root.data = {}; root.lastFileData = {}; root.loaded = true
            } else if (!root.resetting) {
                // settings.json sumiu com a shell viva: regrava o
                // estado atual em vez de divergir em silencio.
                saveTimer.restart()
            }
        }
    }
}
