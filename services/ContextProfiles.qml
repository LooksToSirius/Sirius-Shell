pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"

// Perfis de contexto: um toque aplica um conjunto (nao perturbe,
// cafeina, analisador, dock, widgets, animacoes, wallpaper) e sair
// restaura exatamente o estado anterior. O snapshot anterior fica
// persistido (Config.contextPrevious), entao reiniciar a shell com
// perfil ativo nao perde a volta. Trocar de perfil mantem o
// snapshot original. Timer opcional desativa sozinho.
Singleton {
    id: root
    readonly property string activeId: Config.contextActive
    readonly property var profiles: Config.contextProfiles || []
    function profile(id) {
        return profiles.find(p => p.id === id) || null
    }
    function snapshot() {
        return { dnd: Config.dnd, caffeine: Caffeine.active,
            analyzerEnabled: Config.analyzerEnabled,
            dockEnabled: Config.dockEnabled,
            desktopEnabled: Config.desktopEnabled,
            animationStyle: Config.animationStyle,
            wallpaper: Config.wallpaper }
    }
    function applyState(s) {
        if (!s) return
        Config.set("dnd", s.dnd === true)
        Caffeine.active = s.caffeine === true
        Config.set("analyzerEnabled", s.analyzerEnabled === true)
        Config.set("dockEnabled", s.dockEnabled === true)
        Config.set("desktopEnabled", s.desktopEnabled !== false)
        if (s.animationStyle) Config.set("animationStyle", s.animationStyle)
        if (s.wallpaper !== undefined && s.wallpaper !== Config.wallpaper) {
            Config.set("wallpaper", s.wallpaper)
            if (s.wallpaper) Wallpaper.set(s.wallpaper)
        }
    }
    function activate(id) {
        const p = profile(id)
        if (!p) return false
        if (!Config.contextPrevious)
            Config.set("contextPrevious", snapshot())
        applyState({ dnd: p.dnd, caffeine: p.caffeine,
            analyzerEnabled: p.analyzer, dockEnabled: p.dock,
            desktopEnabled: p.desktop,
            animationStyle: p.animations === "manter" ? Config.animationStyle
                : p.animations,
            wallpaper: p.wallpaper ? p.wallpaper : Config.wallpaper })
        Config.set("contextActive", id)
        const mins = Number(p.timerMinutes) || 0
        if (mins > 0) { offTimer.interval = mins * 60000; offTimer.restart() }
        else offTimer.stop()
        return true
    }
    function deactivate() {
        offTimer.stop()
        if (Config.contextPrevious) applyState(Config.contextPrevious)
        Config.set("contextPrevious", null)
        Config.set("contextActive", "")
    }
    function toggle(id) {
        if (activeId === id) deactivate(); else activate(id)
    }
    function update(id, patch) {
        const next = profiles.map(p => {
            if (p.id !== id) return p
            const copy = {}; for (const k in p) copy[k] = p[k]
            for (const k in patch) copy[k] = patch[k]
            return copy
        })
        Config.set("contextProfiles", next)
        if (activeId === id) activate(id)
    }
    function add() {
        const id = "perfil-" + Date.now()
        const next = profiles.slice()
        next.push({ id: id, name: "", dnd: false, caffeine: false,
            analyzer: true, dock: false, desktop: true,
            animations: "manter", wallpaper: "", timerMinutes: 0 })
        Config.set("contextProfiles", next)
        return id
    }
    function remove(id) {
        if (activeId === id) deactivate()
        Config.set("contextProfiles", profiles.filter(p => p.id !== id))
    }
    Timer { id: offTimer; repeat: false; onTriggered: root.deactivate() }
    IpcHandler {
        target: "sirius-context"
        function list(): string {
            return JSON.stringify(root.profiles.map(p => p.id))
        }
        function activate(id: string): string {
            return root.activate(id) ? "on" : "unknown"
        }
        function deactivate() { root.deactivate() }
        function status(): string { return root.activeId || "off" }
    }
}
