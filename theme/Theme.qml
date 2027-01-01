pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"

// Tema da Sirius: wallpaper (matugen), preset ou cores proprias.
// A paleta efetiva troca na hora conforme Config.themeSource.
Singleton {
    id: root
    property var rawColors: null
    readonly property var wallpaperPalette: {
        const c = rawColors
        const pick = (k, fb) => c && c[k] ? (c[k][Config.mode] || c[k].dark || c[k].default || c[k]) : fb
        return {
            background: pick("background", "#141218"), surface: pick("surface", "#211f26"),
            surfaceVariant: pick("surface_variant", "#49454f"),
            primary: pick("primary", "#d0bcff"), onPrimary: pick("on_primary", "#381e72"),
            secondary: pick("secondary", "#ccc2dc"), tertiary: pick("tertiary", "#efb8c8"),
            text: pick("on_surface", "#e6e0e9"), textVariant: pick("on_surface_variant", "#cac4d0"),
            outline: pick("outline", "#938f99"), error: pick("error", "#f2b8b5")
        }
    }
    readonly property var presets: [
        { id: "sirius-noite", name: I18n.tr("Sirius Noite"), desc: I18n.tr("Preto quente, coral e dourado"),
          background: "#100d10", surface: "#1d181d", surfaceVariant: "#3a323a",
          primary: "#ffb4a3", onPrimary: "#4a1f14", secondary: "#e7bdb4",
          tertiary: "#dbc58c", text: "#f3e9e6", textVariant: "#cbb8b2",
          outline: "#8d7d7a", error: "#ffb4ab" , light: { background: "#faf3ef", surface: "#fffaf7", surfaceVariant: "#ead9d2", primary: "#b3543f", onPrimary: "#ffffff", secondary: "#8a5a4e", tertiary: "#8a6d1f", text: "#2b1d19", textVariant: "#6f554d", outline: "#a68a82", error: "#ba1a1a" }},
        { id: "sirius-abismo", name: I18n.tr("Sirius Abismo"), desc: I18n.tr("Azul profundo e ciano abissal"),
          background: "#071018", surface: "#0e1c28", surfaceVariant: "#24404f",
          primary: "#7ee7e0", onPrimary: "#06333a", secondary: "#9fc7e8",
          tertiary: "#f2d492", text: "#e6f4f6", textVariant: "#a9c4cc",
          outline: "#5d7d88", error: "#ff9d8a" , light: { background: "#e8f2f4", surface: "#f4fafb", surfaceVariant: "#c3dde3", primary: "#0e7c86", onPrimary: "#ffffff", secondary: "#33658a", tertiary: "#9a7414", text: "#10262e", textVariant: "#47636e", outline: "#7d9aa3", error: "#b3261e" }},
        { id: "gruvbox", name: "Gruvbox", desc: I18n.tr("Terroso, quente, retro"),
          background: "#1d2021", surface: "#282828", surfaceVariant: "#504945",
          primary: "#fabd2f", onPrimary: "#3c2a05", secondary: "#b8bb26",
          tertiary: "#fe8019", text: "#ebdbb2", textVariant: "#bdae93",
          outline: "#928374", error: "#fb4934" , light: { background: "#fbf1c7", surface: "#f2e5bc", surfaceVariant: "#d5c4a1", primary: "#b57614", onPrimary: "#ffffff", secondary: "#79740e", tertiary: "#af3a03", text: "#3c3836", textVariant: "#665c54", outline: "#928374", error: "#9d0006" }},
        { id: "catppuccin", name: "Catppuccin", desc: I18n.tr("Mocha suave, malva e rosa"),
          background: "#11111b", surface: "#1e1e2e", surfaceVariant: "#45475a",
          primary: "#cba6f7", onPrimary: "#2a1a4a", secondary: "#89b4fa",
          tertiary: "#f5c2e7", text: "#cdd6f4", textVariant: "#a6adc8",
          outline: "#7f849c", error: "#f38ba8" , light: { background: "#eff1f5", surface: "#e6e9ef", surfaceVariant: "#ccd0da", primary: "#8839ef", onPrimary: "#ffffff", secondary: "#1e66f5", tertiary: "#d20f9e", text: "#4c4f69", textVariant: "#6c6f85", outline: "#9ca0b0", error: "#d20f39" }},
        { id: "tokyo-night", name: "Tokyo Night", desc: I18n.tr("Azul neon de madrugada"),
          background: "#16161e", surface: "#1a1b26", surfaceVariant: "#3b4261",
          primary: "#7aa2f7", onPrimary: "#101a38", secondary: "#bb9af7",
          tertiary: "#7dcfff", text: "#c0caf5", textVariant: "#9aa5ce",
          outline: "#565f89", error: "#f7768e" , light: { background: "#e1e2e7", surface: "#d5d6db", surfaceVariant: "#b4b5b9", primary: "#2e7de9", onPrimary: "#ffffff", secondary: "#9854f1", tertiary: "#007197", text: "#343b58", textVariant: "#6172b0", outline: "#9699a3", error: "#f52a65" }},
        { id: "nord", name: "Nord", desc: I18n.tr("Frio, limpo, polar"),
          background: "#242933", surface: "#2e3440", surfaceVariant: "#4c566a",
          primary: "#88c0d0", onPrimary: "#17303a", secondary: "#81a1c1",
          tertiary: "#a3be8c", text: "#eceff4", textVariant: "#d8dee9",
          outline: "#7b88a1", error: "#bf616a" , light: { background: "#eceff4", surface: "#e5e9f0", surfaceVariant: "#d8dee9", primary: "#5e81ac", onPrimary: "#ffffff", secondary: "#4c7396", tertiary: "#6d8f5a", text: "#2e3440", textVariant: "#4c566a", outline: "#7b88a1", error: "#bf616a" }},
        { id: "rose-pine", name: "Rosé Pine", desc: I18n.tr("Rosa empoeirado e pinho"),
          background: "#191724", surface: "#1f1d2e", surfaceVariant: "#403d52",
          primary: "#ebbcba", onPrimary: "#4a2523", secondary: "#9ccfd8",
          tertiary: "#f6c177", text: "#e0def4", textVariant: "#908caa",
          outline: "#6e6a86", error: "#eb6f92" , light: { background: "#faf4ed", surface: "#fffaf3", surfaceVariant: "#f2e9e1", primary: "#b4637a", onPrimary: "#ffffff", secondary: "#286983", tertiary: "#b97a1e", text: "#575279", textVariant: "#797593", outline: "#9893a5", error: "#c14d6d" }}
    ]
    function presetById(id) {
        for (const p of presets) if (p.id === id) return p
        return presets[0]
    }
    readonly property var customPalette: ({
        background: Config.customColors.background || "#141013",
        surface: Config.customColors.surface || "#211a1e",
        surfaceVariant: lum(Config.customColors.background || "#141013") > 0.55
            ? Qt.darker(Config.customColors.surface || "#211a1e", 1.12)
            : Qt.lighter(Config.customColors.surface || "#211a1e", 1.7),
        primary: Config.customColors.primary || "#ffb4a3",
        onPrimary: Config.customColors.background || "#141013",
        secondary: Config.customColors.accent || "#dbc58c",
        tertiary: Config.customColors.accent || "#dbc58c",
        text: Config.customColors.text || "#f1e6e2",
        textVariant: Qt.darker(Config.customColors.text || "#f1e6e2", 1.35),
        outline: lum(Config.customColors.background || "#141013") > 0.55
            ? Qt.darker(Config.customColors.surface || "#211a1e", 1.45)
            : Qt.lighter(Config.customColors.surface || "#211a1e", 2.2),
        error: "#ffb4ab"
    })
    function lum(hex) {
        const c = Qt.color(hex)
        return 0.2126*c.r + 0.7152*c.g + 0.0722*c.b
    }
    readonly property var palette: Config.themeSource === "preset"
        ? (Config.mode === "light" && presetById(Config.themePreset).light
            ? presetById(Config.themePreset).light : presetById(Config.themePreset))
        : Config.themeSource === "custom" ? customPalette : wallpaperPalette
    // Tema claro de verdade: derivado da paleta efetiva (wallpaper via
    // matugen --mode light, preset com variante clara, custom pela cor).
    readonly property bool light: lum(palette.background) > 0.55

    property color background: palette.background
    property color surface: palette.surface
    property color surfaceVariant: palette.surfaceVariant
    property color primary: palette.primary
    property color onPrimaryColor: palette.onPrimary
    property color secondary: palette.secondary
    property color tertiary: palette.tertiary
    property color textColor: palette.text
    property color textVariant: palette.textVariant
    property color outline: palette.outline
    // Papel erro (Tokens visuais) alcanca tambem quem le
    // Theme.error direto; vazio = paleta, como sempre.
    property color error: (Config.roleColors || {}).error
        || palette.error
    // Superficies dos paineis/capsulas (opacidade configuravel).
    // Decisao de design (2027-01-01): cinza escuro tingido pela
    // paleta, nao preto profundo. O preto #030308 esmagava os
    // degraus de elevacao (card, hover e divisoria sumiam) e a
    // tela LCD nao ganha nada com preto puro; o cinza tingido
    // mantem contraste de texto acima de 13:1 e devolve hierarquia.
    // Painel um degrau acima do fundo, capsula um degrau abaixo
    // do painel: barra e menu leem como a mesma familia.
    function elevate(c, amt, alpha) {
        return Qt.rgba(c.r + (1 - c.r) * amt, c.g + (1 - c.g) * amt,
                       c.b + (1 - c.b) * amt, alpha)
    }
    // Preto profundo e opt-in (Config.surfaceTone); o padrao e o
    // cinza tingido acima. No preto, Design.veil reforca os
    // degraus pra hierarquia nao sumir como sumia antes.
    readonly property bool deepBlack: !light
        && Config.surfaceTone === "preto-profundo"
    // Tinta do material: mica/tingido/acrilico misturam a cor
    // primaria da paleta na superficie (mica e o material opaco
    // tingido pelo wallpaper, sem blur e sem custo por frame).
    function tinted(c, amt, alpha) {
        return Qt.rgba(c.r + (primary.r - c.r) * amt,
                       c.g + (primary.g - c.g) * amt,
                       c.b + (primary.b - c.b) * amt, alpha)
    }
    readonly property real panelTintAmount:
        Config.panelMaterialEffective === "tingido" ? 0.16
        : Config.panelMaterialEffective === "mica" ? 0.10
        : Config.panelMaterialEffective === "acrilico" ? 0.08 : 0
    readonly property color panelBaseColor: light
        ? Qt.rgba(background.r, background.g, background.b,
                  Config.panelMaterialEffective === "translucido"
                      ? Math.max(Config.panelOpacity, 0.84)
                      : Config.panelOpacityEffective)
        : deepBlack
        ? Qt.rgba(3/255, 3/255, 8/255, Config.panelOpacityEffective)
        : elevate(background, 0.045, Config.panelOpacityEffective)
    readonly property color panelColor: panelTintAmount > 0
        ? tinted(panelBaseColor, panelTintAmount, panelBaseColor.a)
        : panelBaseColor
    readonly property color capsuleColor: light
        ? Qt.rgba(background.r, background.g, background.b, Config.capsuleOpacity)
        : deepBlack
        ? Qt.rgba(3/255, 3/255, 8/255, Config.capsuleOpacity)
        : elevate(background, 0.018, Config.capsuleOpacity)
    // Fundo do analisador na mesma familia: cinza tingido no
    // degrau da capsula, preto profundo no modo preto. A escolha
    // de fundo dele (preto/tema/transparente) nao muda; "preto"
    // e "automatico" e que acompanham o tom das superficies.
    readonly property color analyzerBase: (!light && !deepBlack)
        ? elevate(background, 0.018, 1) : Qt.rgba(3/255, 3/255, 8/255, 1)
    // Veu de tela cheia (overview/lock): claro no claro, preto no escuro.
    readonly property color scrim: light
        ? Qt.rgba(background.r, background.g, background.b, 0.55)
        : Qt.rgba(3/255, 3/255, 8/255, 0.6)

    Behavior on background { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on surface { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on primary { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on secondary { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on tertiary { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on textColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }

    // Firefox dinâmico: qualquer troca da paleta efetiva (wallpaper,
    // preset, modo claro/escuro, custom) sincroniza o pywalfox.
    onPaletteChanged: {
        if (Config.sysTermTheme === "sirius") kittySync.restart()
        // Arte do fastfetch nas cores da paleta acompanha junto,
        // inclusive quem nunca escolheu arte na galeria mas usa o
        // tema Sirius no terminal: o logo existente e recolorido,
        // senao ele fica na cor nativa da distro pra sempre.
        if ((Config.sysFastfetchArt !== "" || Config.sysFastfetchRandom
                || Config.sysTermTheme === "sirius")
                && Config.sysFastfetchColor !== "distro")
            fastfetchSync.restart()
        if (Config.sysFirefoxDynamic) pywalfoxSync.restart()
        // Borda das janelas segue a mesma paleta: wallpaper, preset,
        // custom e claro/escuro passam todos por aqui.
        if (Config.sysBorderMode !== "sistema") borderSync.restart()
    }
    Timer {
        id: borderSync
        interval: 900
        onTriggered: { if (borderProc.running) borderProc.again = true; else borderProc.running = true }
    }
    Process {
        id: borderProc
        // Troca de paleta com a sincronizacao ainda rodando nao se
        // perde: marca pra rodar de novo ao sair (a ultima vence).
        property bool again: false
        command: ["python3", Quickshell.shellDir + "/scripts/system.py",
                  "apply-hypr"]
        onExited: if (again) { again = false; running = true }
    }
    // Terminal no tema Sirius: paleta nova ou tom de superficie
    // novo regenera as cores do Kitty e recarrega a instancia viva.
    Connections {
        target: Config
        function onSurfaceToneChanged() {
            if (Config.sysTermTheme === "sirius") kittySync.restart()
        }
    }
    Timer {
        id: kittySync
        interval: 900
        onTriggered: { if (kittyProc.running) kittyProc.again = true; else kittyProc.running = true }
    }
    Process {
        id: kittyProc
        property bool again: false
        command: ["python3", Quickshell.shellDir + "/scripts/system.py",
                  "apply-kitty"]
        onExited: if (again) { again = false; running = true }
    }
    Timer {
        id: fastfetchSync
        interval: 900
        onTriggered: { if (fastfetchProc.running) fastfetchProc.again = true; else fastfetchProc.running = true }
    }
    Process {
        id: fastfetchProc
        property bool again: false
        command: ["python3", Quickshell.shellDir + "/scripts/fastfetch.py",
                  "apply-current"]
        onExited: if (again) { again = false; running = true }
    }
    Timer {
        id: pywalfoxSync
        interval: 900
        onTriggered: { if (pywalfoxProc.running) pywalfoxProc.again = true; else pywalfoxProc.running = true }
    }
    Process {
        id: pywalfoxProc
        property bool again: false
        command: ["python3", Quickshell.shellDir + "/scripts/pywalfox.py", "sync"]
        onExited: if (again) { again = false; running = true }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/sirius-shell/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.rawColors = JSON.parse(text()).colors }
            catch(e) { console.warn("Theme:", e) }
        }
    }
}
