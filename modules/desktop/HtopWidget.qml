import Quickshell
import Quickshell.Io
import QtQuick
import "../../theme"
import "../../config"
import "../../components"

// Widget htop: monitor estilo htop em fonte mono — barras de CPU
// por nucleo, Mem/Swp e tabela dos processos que mais consomem.
// Dados reais de scripts/htop.py (/proc, delta de 0.25s); refresh
// de 2s gated por visivel + desktop ligado: escondido = zero CPU,
// sem processo. Barras sao texto ([|||||     ]) como no htop de
// verdade: zero Canvas, um repaint de texto por tick.
Item {
    id: root
    clip: true

    property var info: null
    property bool failed: false

    readonly property string mono: Config.sysMonoFont
    readonly property int fontPx: width >= 560 ? 13 : 12

    function bar(pct, cells) {
        if (pct === undefined || pct === null || pct < 0)
            return "[" + " ".repeat(cells) + "]"
        const filled = Math.round(Math.max(0, Math.min(100, pct))
                                  / 100 * cells)
        return "[" + "|".repeat(filled) + " ".repeat(cells - filled) + "]"
    }
    function pctText(pct) {
        return (pct === undefined || pct === null || pct < 0)
            ? "  —  " : pct.toFixed(1).padStart(5) + "%"
    }
    function gib(kb) {
        if (!kb) return "0"
        return (kb / 1048576).toFixed(kb >= 1048576 ? 1 : 2) + "G"
    }
    function uptimeText(sec) {
        if (sec === undefined || sec === null || sec < 0) return "—"
        const d = Math.floor(sec / 86400)
        const h = Math.floor(sec % 86400 / 3600)
        const m = Math.floor(sec % 3600 / 60)
        return d > 0 ? d + "d " + h + "h" : h + "h" + String(m).padStart(2, "0")
    }
    // Linhas de processo que cabem sem cortar no meio da tabela.
    readonly property int coreLines: {
        const n = (info && info.cores) ? info.cores.length : 0
        return n > 8 ? Math.ceil(n / 2) : n
    }
    readonly property int maxRows: Math.max(3, Math.min(12,
        Math.floor((height - 120 - coreLines * (fontPx + 5))
                   / (fontPx + 5))))
    function rows() {
        const list = (info && info.processes) || []
        return list.slice(0, maxRows)
    }
    function coreRows() {
        const cores = (info && info.cores) || []
        // Muitos nucleos: duas colunas, como o htop em tela larga.
        const half = cores.length > 8 ? Math.ceil(cores.length / 2)
                                      : cores.length
        const out = []
        for (let i = 0; i < half; i++) {
            const left = i + " " + bar(cores[i], 14) + pctText(cores[i])
            const j = i + half
            out.push(j < cores.length
                ? left + "  " + j + " " + bar(cores[j], 14)
                      + pctText(cores[j])
                : left)
        }
        return out
    }

    Process {
        id: proc
        command: ["python3", Quickshell.shellDir + "/scripts/htop.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.info = JSON.parse(text); root.failed = false }
                catch (e) { root.failed = true }
            }
        }
        onExited: (code, status) => { if (code !== 0) root.failed = true }
    }
    Timer { interval: 2000; repeat: true; triggeredOnStart: true
            running: root.visible && Config.desktopEnabled
            onTriggered: if (!proc.running) proc.running = true }

    Column {
        anchors.fill: parent
        anchors.margins: Design.space16
        spacing: 3

        Row {
            width: parent.width
            spacing: Design.space8
            Label {
                text: "$ htop"
                color: Design.accent
                font.family: root.mono
                font.pixelSize: root.fontPx + 1
                font.weight: Font.Bold
            }
            Label {
                width: parent.width - 90
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                text: root.info
                    ? I18n.tr("Tarefas") + " " + root.info.tasks.total
                      + " · " + I18n.tr("Carga") + " "
                      + (root.info.load || []).join(" ")
                      + " · " + root.uptimeText(root.info.uptimeSec)
                    : root.failed ? I18n.tr("Sem dados")
                                  : I18n.tr("Carregando…")
                color: Design.muted
                font.family: root.mono
                font.pixelSize: root.fontPx
            }
        }

        Repeater {
            model: root.coreRows()
            delegate: Label {
                required property string modelData
                text: modelData
                color: Theme.tertiary
                font.family: root.mono
                font.pixelSize: root.fontPx
            }
        }
        Label {
            text: root.info
                ? "Mem " + root.bar(root.info.mem.pct, 14)
                  + root.pctText(root.info.mem.pct) + " "
                  + root.gib(root.info.mem.usedKb) + "/"
                  + root.gib(root.info.mem.totalKb)
                  + "   Swp " + root.bar(root.info.swap.pct, 10)
                  + root.pctText(root.info.swap.pct) + " "
                  + root.gib(root.info.swap.usedKb) + "/"
                  + root.gib(root.info.swap.totalKb)
                : ""
            color: Design.accent
            font.family: root.mono
            font.pixelSize: root.fontPx
            elide: Text.ElideRight
            width: parent.width
        }

        Rectangle {
            width: parent.width; height: 1
            color: Design.hairline; opacity: 0.7
        }
        Label {
            width: parent.width
            text: "  PID USER     CPU%  MEM%  RSS     " + I18n.tr("Comando")
            color: Design.muted
            font.family: root.mono
            font.pixelSize: root.fontPx
            font.weight: Font.Bold
            elide: Text.ElideRight
        }
        Repeater {
            model: root.rows()
            delegate: Row {
                required property var modelData
                width: parent.width
                spacing: 0
                Label {
                    width: 300
                    text: String(modelData.pid).padStart(5) + " "
                        + String(modelData.user || "—").slice(0, 8).padEnd(9)
                        + modelData.cpu.toFixed(1).padStart(5) + " "
                        + modelData.mem.toFixed(1).padStart(5) + " "
                        + root.gib(modelData.rssKb).padStart(6) + "  "
                    color: modelData.cpu >= 50 ? Design.danger
                                               : Design.ink
                    font.family: root.mono
                    font.pixelSize: root.fontPx
                }
                Label {
                    width: parent.width - 300
                    text: modelData.command
                    color: Design.muted
                    font.family: root.mono
                    font.pixelSize: root.fontPx
                    elide: Text.ElideRight
                }
            }
        }
    }
}
