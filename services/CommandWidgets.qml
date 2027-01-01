pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"
import "../config/widgetopts.js" as WidgetOpts

// Coleta do widget declarativo de texto/comando: UMA vez pra
// todos os monitores, como o BarStats. So existe processo pra
// instancia de comando visivel na barra; widget ausente, oculto
// ou em modo texto nao roda nada. Intervalo minimo e timeout
// vem de widgetopts.js (padrao calmo, teto alto opt-in), e um
// comando lento nunca sobrepoe a proxima coleta.
Singleton {
    id: root
    // commandKey -> { text, ok } da ultima coleta
    property var outputs: ({})
    function outputFor(id) {
        const key = WidgetOpts.commandKey(
            id, Config.widgetOpts(id))
        return outputs[key] || null
    }
    // Instancias de comando visiveis em qualquer layout,
    // deduplicadas pela chave de coleta (mesma instancia em
    // dois monitores roda uma vez so).
    readonly property var jobs: {
        const seen = {}
        const out = []
        const layouts = [Config.layoutFor("")]
        for (const name in Config.barLayoutsByScreen)
            layouts.push(Config.layoutFor(name))
        for (const layout of layouts)
            for (const zone of ["left", "center", "right"])
                for (const e of layout[zone]) {
                    if (e.type !== "command"
                            || !Config.widgetVisible(e.id))
                        continue
                    const opts = Config.widgetOpts(e.id)
                    if ((opts.mode || "command") !== "command")
                        continue
                    const command = String(opts.command || "")
                    if (command.trim() === "") continue
                    const key = WidgetOpts.commandKey(e.id, opts)
                    if (seen[key]) continue
                    seen[key] = true
                    out.push({ key: key, command: command,
                        interval: WidgetOpts.commandInterval(
                            opts.interval),
                        timeout: WidgetOpts.commandTimeout(
                            opts.timeout) })
                }
        return out
    }
    Repeater {
        model: root.jobs
        delegate: Item {
            required property var modelData
            Process {
                id: proc
                // timeout(1) mata comando travado; a saida e
                // cortada na primeira linha util, sem parede
                // de texto na barra.
                command: ["timeout", "--signal=TERM",
                    modelData.timeout + "s", "sh", "-c",
                    modelData.command]
                stdout: StdioCollector { id: collector }
                onExited: code => {
                    const lines = collector.text.split("\n")
                        .map(l => l.trim())
                        .filter(l => l !== "")
                    const next = {}
                    for (const k in root.outputs)
                        next[k] = root.outputs[k]
                    next[modelData.key] = {
                        text: (lines[0] || "").slice(0, 120),
                        ok: code === 0 }
                    root.outputs = next
                }
            }
            Timer {
                interval: modelData.interval * 1000
                repeat: true
                triggeredOnStart: true
                running: true
                onTriggered: if (!proc.running) proc.running = true
            }
        }
    }
}
