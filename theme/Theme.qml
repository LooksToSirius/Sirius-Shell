pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"

// Tema da Sirius: wallpaper (matugen), preset ou cores proprias.
// A paleta efetiva troca na hora conforme Config.themeSource.
Singleton {
    id: root
    property var wallpaperPalette: ({
        background: "#141218", surface: "#211f26", surfaceVariant: "#49454f",
        primary: "#d0bcff", onPrimary: "#381e72", secondary: "#ccc2dc",
        tertiary: "#efb8c8", text: "#e6e0e9", textVariant: "#cac4d0",
        outline: "#938f99", error: "#f2b8b5"
    })
    readonly property var presets: [
        { id: "sirius-noite", name: "Sirius Noite", desc: I18n.tr("Preto quente, coral e dourado"),
          background: "#100d10", surface: "#1d181d", surfaceVariant: "#3a323a",
          primary: "#ffb4a3", onPrimary: "#4a1f14", secondary: "#e7bdb4",
          tertiary: "#dbc58c", text: "#f3e9e6", textVariant: "#cbb8b2",
          outline: "#8d7d7a", error: "#ffb4ab" },
        { id: "rain-world", name: "Rain World", desc: I18n.tr("Azul profundo e ciano de iterador"),
          background: "#071018", surface: "#0e1c28", surfaceVariant: "#24404f",
          primary: "#7ee7e0", onPrimary: "#06333a", secondary: "#9fc7e8",
          tertiary: "#f2d492", text: "#e6f4f6", textVariant: "#a9c4cc",
          outline: "#5d7d88", error: "#ff9d8a" },
        { id: "gruvbox", name: "Gruvbox", desc: I18n.tr("Terroso, quente, retro"),
          background: "#1d2021", surface: "#282828", surfaceVariant: "#504945",
          primary: "#fabd2f", onPrimary: "#3c2a05", secondary: "#b8bb26",
          tertiary: "#fe8019", text: "#ebdbb2", textVariant: "#bdae93",
          outline: "#928374", error: "#fb4934" },
        { id: "catppuccin", name: "Catppuccin", desc: I18n.tr("Mocha suave, malva e rosa"),
          background: "#11111b", surface: "#1e1e2e", surfaceVariant: "#45475a",
          primary: "#cba6f7", onPrimary: "#2a1a4a", secondary: "#89b4fa",
          tertiary: "#f5c2e7", text: "#cdd6f4", textVariant: "#a6adc8",
          outline: "#7f849c", error: "#f38ba8" },
        { id: "tokyo-night", name: "Tokyo Night", desc: I18n.tr("Azul neon de madrugada"),
          background: "#16161e", surface: "#1a1b26", surfaceVariant: "#3b4261",
          primary: "#7aa2f7", onPrimary: "#101a38", secondary: "#bb9af7",
          tertiary: "#7dcfff", text: "#c0caf5", textVariant: "#9aa5ce",
          outline: "#565f89", error: "#f7768e" },
        { id: "nord", name: "Nord", desc: I18n.tr("Frio, limpo, polar"),
          background: "#242933", surface: "#2e3440", surfaceVariant: "#4c566a",
          primary: "#88c0d0", onPrimary: "#17303a", secondary: "#81a1c1",
          tertiary: "#a3be8c", text: "#eceff4", textVariant: "#d8dee9",
          outline: "#7b88a1", error: "#bf616a" },
        { id: "rose-pine", name: "Rosé Pine", desc: I18n.tr("Rosa empoeirado e pinho"),
          background: "#191724", surface: "#1f1d2e", surfaceVariant: "#403d52",
          primary: "#ebbcba", onPrimary: "#4a2523", secondary: "#9ccfd8",
          tertiary: "#f6c177", text: "#e0def4", textVariant: "#908caa",
          outline: "#6e6a86", error: "#eb6f92" }
    ]
    function presetById(id) {
        for (const p of presets) if (p.id === id) return p
        return presets[0]
    }
    readonly property var customPalette: ({
        background: Config.customColors.background || "#141013",
        surface: Config.customColors.surface || "#211a1e",
        surfaceVariant: Qt.lighter(Config.customColors.surface || "#211a1e", 1.7),
        primary: Config.customColors.primary || "#ffb4a3",
        onPrimary: Config.customColors.background || "#141013",
        secondary: Config.customColors.accent || "#dbc58c",
        tertiary: Config.customColors.accent || "#dbc58c",
        text: Config.customColors.text || "#f1e6e2",
        textVariant: Qt.darker(Config.customColors.text || "#f1e6e2", 1.35),
        outline: Qt.lighter(Config.customColors.surface || "#211a1e", 2.2),
        error: "#ffb4ab"
    })
    readonly property var palette: Config.themeSource === "preset"
        ? presetById(Config.themePreset)
        : Config.themeSource === "custom" ? customPalette : wallpaperPalette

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
    property color error: palette.error
    // Superficies translucidas dos paineis/capsulas (opacidade configuravel).
    // No tema wallpaper mantem o preto aprovado #030308; preset/custom tinge.
    readonly property color panelColor: Config.themeSource === "wallpaper"
        ? Qt.rgba(3/255, 3/255, 8/255, Config.panelOpacity)
        : Qt.rgba(background.r, background.g, background.b, Config.panelOpacity)
    readonly property color capsuleColor: Config.themeSource === "wallpaper"
        ? Qt.rgba(3/255, 3/255, 8/255, Config.capsuleOpacity)
        : Qt.rgba(background.r, background.g, background.b, Config.capsuleOpacity)

    Behavior on background { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on surface { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on primary { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on secondary { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on tertiary { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
    Behavior on textColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/sirius-shell/colors.json"
        watchChanges: true
        onLoaded: {
            try {
                const c = JSON.parse(text()).colors
                const pick = k => c[k] && (c[k][Config.mode] || c[k].dark || c[k].default || c[k])
                root.wallpaperPalette = {
                    background: pick("background") || "#141218",
                    surface: pick("surface") || "#211f26",
                    surfaceVariant: pick("surface_variant") || "#49454f",
                    primary: pick("primary") || "#d0bcff",
                    onPrimary: pick("on_primary") || "#381e72",
                    secondary: pick("secondary") || "#ccc2dc",
                    tertiary: pick("tertiary") || "#efb8c8",
                    text: pick("on_surface") || "#e6e0e9",
                    textVariant: pick("on_surface_variant") || "#cac4d0",
                    outline: pick("outline") || "#938f99",
                    error: pick("error") || "#f2b8b5"
                }
            } catch(e) { console.warn("Theme:", e) }
        }
    }
}
