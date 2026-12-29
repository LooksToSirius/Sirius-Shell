pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"

// Jogos (fusao design+implementacao+programacao): modo jogo
// (DND/cafeina/animacoes/analisador com restauracao), estado real das
// ferramentas via scripts/games.py, instalar abrindo o terminal do
// usuario, toggles MangoHud/GameMode/governor/GPU e comando de
// lancamento Steam. Performance: nada roda com a aba fechada —
// status so com tabOpen; acoes sao Process pontuais.
Singleton {
    id: root
    property bool tabOpen: false
    readonly property bool active: Config.gameModeEnabled

    // Estado real (games.py status); sem leitura, ausente — nunca finge.
    property var tools: []          // [{id,name,installed,version,...}]
    property var installed: ({})    // id -> bool
    property var busy: ({})         // id -> bool (instalacao disparada)
    property var statusData: ({})   // cpuGovernor/amdGpus/gamemode/mangohud
    property bool toolsKnown: false
    readonly property string currentGovernor:
        (statusData.cpuGovernor && statusData.cpuGovernor.current
         && statusData.cpuGovernor.current.length > 0)
            ? statusData.cpuGovernor.current[0] : Config.gameCpuGovernor
    readonly property string currentGpuProfile: {
        const gpus = statusData.amdGpus || []
        if (gpus.length === 0 || !gpus[0].performanceLevel)
            return Config.gameGpuProfile
        const lvl = gpus[0].performanceLevel
        return lvl === "high" ? "performance"
             : lvl === "low" ? "economy" : "auto"
    }

    function refresh() { if (tabOpen) detect.running = true }
    onTabOpenChanged: if (tabOpen) refresh()

    Process {
        id: detect
        command: ["python3", Quickshell.shellDir + "/scripts/games.py", "status"]
        running: false
        stdout: StdioCollector { onStreamFinished: {
            try {
                const r = JSON.parse(text)
                root.tools = r.tools || []
                const map = {}
                for (const t of root.tools) map[t.id] = t.installed === true
                root.installed = map
                root.statusData = r
                root.toolsKnown = true
            } catch (e) {}
        } }
    }

    // Acoes pontuais no backend; fila simples, uma por vez.
    property var actionQueue: []
    function runGames(args, after) {
        actionQueue.push({ args: args, after: after || null })
        pumpActions()
    }
    function pumpActions() {
        if (actionProc.running || actionQueue.length === 0) return
        const job = actionQueue.shift()
        actionProc.job = job
        actionProc.command = ["python3", Quickshell.shellDir + "/scripts/games.py"]
            .concat(job.args)
        actionProc.running = true
    }
    Process {
        id: actionProc
        property var job: null
        running: false
        stdout: StdioCollector { onStreamFinished: {
            const job = actionProc.job
            actionProc.job = null
            if (job && job.after) job.after(text)
            root.pumpActions()
        } }
    }

    function install(id) {
        const b = {}; for (const k in busy) b[k] = busy[k]
        b[id] = true; busy = b
        // games.py install abre o terminal (senha do usuario la) e
        // volta na hora; busy cai e o estado rele — instalado so
        // aparece quando o pacman/AUR realmente terminar.
        runGames(["install", id], () => {
            const c = {}; for (const k in root.busy) c[k] = root.busy[k]
            delete c[id]; root.busy = c
            root.refresh()
        })
    }
    function setUseGamemode(on) {
        Config.set("gameUseGamemode", on)
        if (on) runGames(["gamemode-set", "general", "desiredgov",
                          Config.gameCpuGovernor])
    }
    function setUseMangohud(on) {
        Config.set("gameUseMangohud", on)
        runGames(["mangohud-set", "no_display", on ? "0" : "1"])
    }
    function setHudPreset(name) {
        Config.set("gameHudPreset", name)
        runGames(["mangohud-preset", name])
    }
    function setFpsLimit(n) {
        Config.set("gameFpsLimit", n)
        runGames(["mangohud-set", "fps_limit", String(n)])
    }
    function setGovernor(name) {
        Config.set("gameCpuGovernor", name)
        // Abre terminal pro sudo; estado real rele ao voltar pra aba.
        runGames(["governor-set", name])
        runGames(["gamemode-set", "general", "desiredgov", name])
    }
    function setGpuProfile(profile) {
        Config.set("gameGpuProfile", profile)
        const level = profile === "performance" ? "high"
                    : profile === "economy" ? "low" : "auto"
        runGames(["gpu-perf-set", level])
        runGames(["gamemode-set", "gpu", "amd_performance_level", level])
    }
    function copyLaunch() {
        Quickshell.execDetached(["sh", "-c",
            "printf %s \"$1\" | wl-copy", "sirius-games", launchCommand("%command%")])
    }

    // Estado anterior pra restaurar ao sair do modo jogo.
    property var saved: null
    function setGameMode(on) {
        if (on === Config.gameModeEnabled && (on === (saved !== null))) return
        if (on) {
            saved = { dnd: Config.dnd, caffeine: Caffeine.active,
                      animationStyle: Config.animationStyle,
                      analyzerEnabled: Config.analyzerEnabled }
            if (Config.gameDnd) Config.set("dnd", true)
            if (Config.gameCaffeine) Caffeine.active = true
            if (Config.gameReduceAnimations) Config.set("animationStyle", "desligada")
            if (Config.gameAnalyzerOff) Config.set("analyzerEnabled", false)
        } else if (saved) {
            Config.set("dnd", saved.dnd)
            Caffeine.active = saved.caffeine
            Config.set("animationStyle", saved.animationStyle)
            Config.set("analyzerEnabled", saved.analyzerEnabled)
            saved = null
        }
        Config.set("gameModeEnabled", on)
    }
    function toggle() { setGameMode(!Config.gameModeEnabled) }

    // Monta (nao executa) o comando — espelha games.py launch-options:
    // opcoes livres, MANGOHUD=1, gamemoderun, gamescope --mangoapp.
    // Limite de FPS vive no MangoHud.conf (fps_limit), nao aqui.
    function launchCommand(cmd) {
        const parts = []
        const extra = Config.gameLaunchOptions.trim()
        if (extra !== "") parts.push(extra)
        if (Config.gameUseMangohud && !Config.gameUseGamescope)
            parts.push("MANGOHUD=1")
        if (Config.gameUseGamemode) parts.push("gamemoderun")
        if (Config.gameUseGamescope) {
            let gs = "gamescope -W " + Config.gameGamescopeWidth
                + " -H " + Config.gameGamescopeHeight
                + " -r " + Config.gameGamescopeRefresh
            if (Config.gameUseMangohud) gs += " --mangoapp"
            parts.push(gs + " --")
        }
        parts.push(cmd)
        return parts.join(" ")
    }
    function statusJson() {
        return JSON.stringify({ active: active, tabOpen: tabOpen,
            toolsKnown: toolsKnown,
            tools: tools.map(t => ({ id: t.id, installed: t.installed })) })
    }

    IpcHandler {
        target: "sirius-games"
        function toggle() { root.toggle() }
        function on() { root.setGameMode(true) }
        function off() { root.setGameMode(false) }
        function status(): string { return root.statusJson() }
        function refresh() { root.refresh() }
        function launch(cmd: string): string { return root.launchCommand(cmd) }
    }
}
