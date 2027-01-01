pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../config"
import "../theme"

// Sons da Sirius: tema proprio em assets/sounds (sintese limpa,
// scripts/generate-sounds.py), gramatica melodica unica em Re
// dorico. Abrir sobe, fechar desce, confirmar resolve, negar nao
// resolve.
//
// Perfis: silencioso nao carrega nem o motor (custo zero);
// essencial e o padrao (login, notificacao, erro, captura,
// dispositivo, bateria, volume); expressivo soma painel espacial,
// workspace com altura, toggle, clipboard e wallpaper. Hover,
// rolagem e tecla nunca tem som, em perfil nenhum.
//
// Teto rigido: o ganho efetivo e o menor entre o slider e
// ceilingGain, e cada arquivo ja nasce abaixo de -6 dBFS. Subir
// a musica nao sobe o clique na mesma proporcao.
Singleton {
    id: root

    readonly property real ceilingGain: 0.6
    readonly property string profile: Config.soundProfile
    readonly property bool enabled: profile !== "silencioso"
    readonly property real gain:
        Math.min(Math.max(0, Math.min(100, Config.soundVolume)) / 100,
            ceilingGain)

    // evento -> [arquivo, categoria, nivel, prioridade]
    // nivel: 0 essencial, 1 expressivo. prioridade: 2 corta voz.
    readonly property var catalog: ({
        "desktop-login": ["desktop-login", "system", 0, 1],
        "desktop-logout": ["desktop-logout", "system", 0, 1],
        "message-new-instant": ["message-new-instant", "notifications", 0, 1],
        "dialog-warning": ["dialog-warning", "alerts", 0, 1],
        "dialog-error": ["dialog-error", "alerts", 0, 2],
        "dialog-question": ["dialog-question", "alerts", 0, 1],
        "dialog-information": ["dialog-information", "notifications", 0, 1],
        "screen-capture": ["screen-capture", "system", 0, 1],
        "x-sirius-record-start": ["x-sirius-record-start", "system", 0, 1],
        "x-sirius-record-stop": ["x-sirius-record-stop", "system", 0, 1],
        "device-added": ["device-added", "system", 0, 1],
        "device-removed": ["device-removed", "system", 0, 1],
        "x-sirius-device-failed": ["x-sirius-device-failed", "alerts", 0, 2],
        "network-connectivity-established":
            ["network-connectivity-established", "system", 0, 1],
        "network-connectivity-lost":
            ["network-connectivity-lost", "alerts", 0, 1],
        "power-plug": ["power-plug", "system", 0, 1],
        "power-unplug": ["power-unplug", "system", 0, 1],
        "battery-low": ["battery-low", "alerts", 0, 2],
        "x-sirius-battery-critical":
            ["x-sirius-battery-critical", "alerts", 0, 2],
        "battery-full": ["battery-full", "system", 0, 1],
        "desktop-screen-lock": ["desktop-screen-lock", "system", 0, 1],
        "x-sirius-unlock": ["x-sirius-unlock", "system", 0, 1],
        "complete-download": ["complete-download", "notifications", 0, 1],
        "complete-copy": ["complete-copy", "notifications", 0, 1],
        "software-update-available":
            ["software-update-available", "notifications", 0, 1],
        "software-update-urgent":
            ["software-update-urgent", "alerts", 0, 2],
        "alarm-clock-elapsed": ["alarm-clock-elapsed", "alerts", 0, 2],
        "trash-empty": ["trash-empty", "system", 0, 1],
        "file-trash": ["file-trash", "system", 0, 1],
        "audio-volume-change": ["audio-volume-change", "system", 0, 1],
        "x-sirius-toggle-on": ["x-sirius-toggle-on", "interface", 1, 0],
        "x-sirius-toggle-off": ["x-sirius-toggle-off", "interface", 1, 0],
        "x-sirius-clipboard-copy":
            ["x-sirius-clipboard-copy", "interface", 1, 0],
        "x-sirius-clipboard-denied":
            ["x-sirius-clipboard-denied", "interface", 1, 1],
        "search-results": ["search-results", "interface", 1, 0],
        "search-results-empty": ["search-results-empty", "interface", 1, 0],
        "x-sirius-lock-on": ["x-sirius-lock-on", "interface", 1, 0],
        "x-sirius-lock-off": ["x-sirius-lock-off", "interface", 1, 0],
        "x-sirius-context-change":
            ["x-sirius-context-change", "interface", 1, 0],
        "x-sirius-game-on": ["x-sirius-game-on", "interface", 1, 0],
        "x-sirius-game-off": ["x-sirius-game-off", "interface", 1, 0]
    })
    readonly property var essentialFiles: [
        "desktop-login", "message-new-instant", "dialog-warning",
        "dialog-error", "screen-capture", "audio-volume-change",
        "x-sirius-volume-4", "desktop-screen-lock", "x-sirius-unlock",
        "battery-low", "power-plug", "power-unplug",
        "device-added", "device-removed"]

    readonly property bool fullscreenActive: {
        const tops = ToplevelManager.toplevels.values || []
        for (const t of tops) if (t && t.fullscreen) return true
        return false
    }

    property var lastAt: ({})
    property double lastNotificationAt: 0

    Loader {
        id: engineLoader
        active: root.enabled
        source: "SoundEngine.qml"
        onLoaded: preloadTimer.restart()
    }
    Timer { id: preloadTimer; interval: 2500
        onTriggered: if (engineLoader.item)
            engineLoader.item.preload(root.essentialFiles) }

    function categoryOn(cat) {
        if (cat === "notifications") return Config.soundCatNotifications
        if (cat === "alerts") return Config.soundCatAlerts
        if (cat === "system") return Config.soundCatSystem
        return Config.soundCatInterface
    }

    function resolveFile(name, opts) {
        opts = opts || {}
        if (name === "x-sirius-panel-open" || name === "x-sirius-panel-close") {
            const pan = opts.pan || 0
            const pos = pan < -0.15 ? "left" : pan > 0.15 ? "right" : "center"
            return name + "-" + pos
        }
        if (name === "x-sirius-workspace") {
            const ws = Math.max(1, Math.min(10, opts.workspace || 1))
            return name + "-" + (opts.direction === "left" ? "left" : "right")
                + "-" + ws
        }
        if (name === "x-sirius-volume")
            return name + "-" + Math.max(0, Math.min(8, opts.step || 0))
        if (name === "x-sirius-wallpaper")
            return name + "-" + Math.max(0, Math.min(5, opts.hue || 0))
        const entry = catalog[name]
        return entry ? entry[0] : name
    }

    function entryFor(name) {
        if (catalog[name]) return catalog[name]
        if (name.startsWith("x-sirius-panel-")
                || name === "x-sirius-workspace"
                || name === "x-sirius-wallpaper")
            return [name, "interface", 1, 0]
        if (name === "x-sirius-volume")
            return [name, "system", 0, 1]
        return null
    }

    // opts: pan (-1..1), workspace, direction, step, hue, force
    // (pre-visualizacao nas configuracoes fura perfil e categoria,
    // mas nunca o teto de volume).
    function play(name, opts) {
        opts = opts || {}
        const entry = entryFor(name)
        if (!entry) return false
        if (!opts.force) {
            if (!enabled) return false
            if (entry[2] === 1 && profile !== "expressivo") return false
            if (!categoryOn(entry[1])) return false
            // Nao perturbe: so alarme e bateria critica furam.
            if (Config.dnd && name !== "alarm-clock-elapsed"
                    && name !== "x-sirius-battery-critical")
                return false
            // Tela cheia e gravacao: interface e notificacao calam,
            // alerta sai com volume reduzido.
            if ((fullscreenActive && Config.soundFullscreenMute)
                    || SessionState.recording) {
                if (entry[1] !== "alerts") return false
            }
            const now = Date.now()
            // Rajada de notificacao vira um som so.
            if (entry[1] === "notifications") {
                if (now - lastNotificationAt < 1500) return false
                lastNotificationAt = now
            }
            // Mesmo evento tem janela minima; volume, 80 ms.
            const windowMs = name === "x-sirius-volume" ? 80 : 300
            if (lastAt[name] && now - lastAt[name] < windowMs)
                return false
            const next = {}
            for (const k in lastAt) next[k] = lastAt[k]
            next[name] = now
            lastAt = next
        }
        if (!engineLoader.item) {
            // Motor ainda carregando (primeiro som apos ligar o
            // perfil): liga e agenda uma vez, sem processo novo.
            if (!enabled && !opts.force) return false
            engineLoader.active = true
            retryTimer.file = resolveFile(name, opts)
            retryTimer.priority = entry[3]
            retryTimer.restart()
            return true
        }
        let g = gain
        if ((fullscreenActive || SessionState.recording)
                && entry[1] === "alerts" && !opts.force)
            g *= 0.5
        return engineLoader.item.play(resolveFile(name, opts), g, entry[3])
    }
    Timer { id: retryTimer; interval: 350
        property string file: ""
        property int priority: 0
        onTriggered: if (engineLoader.item)
            engineLoader.item.play(file, root.gain, priority) }

    function preview(name) { return play(name, { force: true }) }
    function volumeNote(level, muted) {
        const step = muted || level <= 0.001 ? 0
            : 1 + Math.round(Math.min(1, level) * 7)
        return play("x-sirius-volume", { step: step })
    }
    function panelSound(open, triggerX, screenWidth) {
        const pan = triggerX >= 0 && screenWidth > 0
            ? Math.max(-0.35, Math.min(0.35,
                (triggerX / screenWidth - 0.5) * 0.7))
            : 0
        return play(open ? "x-sirius-panel-open" : "x-sirius-panel-close",
            { pan: pan })
    }

    IpcHandler {
        target: "sirius-sounds"
        function play(name: string): void { root.play(name) }
        function preview(name: string): void { root.preview(name) }
        function status(): string {
            return root.profile + " volume=" + Config.soundVolume
                + " gain=" + root.gain.toFixed(2)
        }
    }

    // ---- Login: uma vez por sessao, reload nao repete ----
    Process { id: loginMarker
        command: ["sh", "-c",
            "d=\"${XDG_RUNTIME_DIR:-/tmp}\"; "
            + "if [ -e \"$d/sirius-sound-login\" ]; then echo old; "
            + "else : > \"$d/sirius-sound-login\"; echo new; fi"]
        stdout: StdioCollector { onStreamFinished: {
            if (text.trim() === "new") loginTimer.restart()
        } } }
    Timer { id: loginTimer; interval: 900
        onTriggered: root.play("desktop-login") }
    Component.onCompleted: loginMarker.running = true

    // ---- Workspace: direcao e altura pelo numero (expressivo) ----
    property int lastWs: -1
    Connections { target: BarStats
        function onFocusedWsIdChanged() {
            const ws = BarStats.focusedWsId
            if (root.lastWs > 0 && ws > 0 && ws !== root.lastWs)
                root.play("x-sirius-workspace", {
                    workspace: ws,
                    direction: ws < root.lastWs ? "left" : "right" })
            if (ws > 0) root.lastWs = ws
        }
        function onNetworkNameChanged() {
            const name = BarStats.networkName
            if (root.lastNetwork === null) { root.lastNetwork = name; return }
            if (name && name !== root.lastNetwork)
                root.play("network-connectivity-established")
            else if (!name && root.lastNetwork)
                root.play("network-connectivity-lost")
            root.lastNetwork = name
        }
    }
    property var lastNetwork: null

    // ---- Bateria e carregador (UPower via BarStats) ----
    property int batteryBand: -1   // 0 normal, 1 fraca, 2 critica
    property int batteryState: -1
    property double lastCriticalAt: 0
    Timer { interval: 30000; repeat: true; triggeredOnStart: true
        running: root.enabled
        onTriggered: root.checkBattery() }
    function checkBattery() {
        // So a bateria do notebook alerta: dispositivo conectado e
        // bateria ausente (desktop) nunca viram critica.
        const dev = BarStats.batteryMain
        if (!dev) { batteryBand = -1; batteryState = -1; return }
        const pct = dev.pct
        const state = dev.state === "charging" ? 1
            : dev.state === "discharging" ? 2
            : dev.state === "full" ? 4 : 0
        if (batteryState >= 0 && state !== batteryState) {
            if (state === 1) play("power-plug")
            else if (state === 2) play("power-unplug")
            else if (state === 4) play("battery-full")
        }
        batteryState = state
        if (state === 2 && Config.batteryLowAlerts) {
            const band = pct <= 8 ? 2 : pct <= 20 ? 1 : 0
            if (band > batteryBand && band === 1) play("battery-low")
            if (band === 2
                    && Date.now() - lastCriticalAt > 5 * 60 * 1000) {
                lastCriticalAt = Date.now()
                play("x-sirius-battery-critical")
            }
            batteryBand = band
        } else batteryBand = 0
    }

    // ---- USB: conectou sobe, desconectou desce (essencial) ----
    // udevadm monitor so existe com som ligado; silencioso nao
    // sobe processo nenhum. Hub enumera varios dispositivos de
    // uma vez: a janela de 700 ms agrupa a rajada num som so,
    // sem alarme e sob o mesmo teto de volume.
    property string usbPending: ""
    Timer { id: usbTimer; interval: 700
        onTriggered: {
            if (root.usbPending)
                root.play(root.usbPending === "add"
                    ? "device-added" : "device-removed")
            root.usbPending = ""
        } }
    Process { id: usbWatch
        running: root.enabled
        command: ["udevadm", "monitor", "--udev",
            "--subsystem-match=usb/usb_device"]
        stdout: SplitParser { onRead: line => {
            const m = line.match(/\b(add|remove)\b/)
            if (!m) return
            root.usbPending = m[1]
            usbTimer.restart()
        } }
        onExited: if (root.enabled) usbRestart.restart()
    }
    Timer { id: usbRestart; interval: 5000
        onTriggered: if (root.enabled && !usbWatch.running)
            usbWatch.running = true }

    // ---- Wallpaper: nota pela matiz dominante (expressivo) ----
    property string lastWallpaper: ""
    Timer { id: wallpaperTimer; interval: 600
        onTriggered: {
            const hue = Theme.primary.hslHue
            const sector = hue < 0 ? 0
                : Math.floor(((hue + 1 / 12) % 1) * 6)
            root.play("x-sirius-wallpaper", { hue: sector })
        } }
    Connections { target: Wallpaper
        function onCurrentChanged() {
            const cur = Wallpaper.current
            if (!cur || cur === root.lastWallpaper) return
            const first = root.lastWallpaper === ""
            root.lastWallpaper = cur
            if (!first) wallpaperTimer.restart()
        }
    }

    // ---- Clipboard: copiou e recusou segredo (expressivo) ----
    // Sem polling: FileView vigia os arquivos de estado. A recusa
    // grava um carimbo (scripts/clipboard.py), nunca o conteudo.
    property bool clipWatchReady: false
    Timer { interval: 1500; running: true
        onTriggered: root.clipWatchReady = true }
    FileView {
        path: Quickshell.env("HOME")
            + "/.local/state/sirius-shell/clipboard.json"
        watchChanges: true
        onFileChanged: if (root.clipWatchReady)
            root.play("x-sirius-clipboard-copy")
    }
    FileView {
        path: Quickshell.env("HOME")
            + "/.local/state/sirius-shell/clipboard-denied"
        watchChanges: true
        onFileChanged: if (root.clipWatchReady)
            root.play("x-sirius-clipboard-denied")
    }

    // ---- Toggle: nao perturbe e cafeina (expressivo) ----
    Connections { target: Config
        function onDndChanged() {
            if (root.clipWatchReady)
                root.play(Config.dnd ? "x-sirius-toggle-on"
                    : "x-sirius-toggle-off")
        }
    }
    Connections { target: Config
        function onContextActiveChanged() {
            if (root.clipWatchReady)
                root.play("x-sirius-context-change")
        }
        function onGameModeEnabledChanged() {
            if (root.clipWatchReady)
                root.play(Config.gameModeEnabled ? "x-sirius-game-on"
                    : "x-sirius-game-off")
        }
    }
    Connections { target: Caffeine
        function onActiveChanged() {
            if (root.clipWatchReady)
                root.play(Caffeine.active ? "x-sirius-toggle-on"
                    : "x-sirius-toggle-off")
        }
    }
}
