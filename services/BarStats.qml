pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import "../config"

// Coleta da barra UMA vez para todos os monitores: sistema, rede,
// bateria e workspaces. Antes cada barra spawnava os proprios
// processos; com barra por monitor isso multiplicaria custo idle.
// Poll so do widget visivel, como era na barra unica -- exceto o
// coletor de sistema, que roda sempre: ele alimenta o historico
// continuo de CPU/RAM do Monitoramento (61 pontos a 1 Hz), pra o
// grafico abrir ja cheio com o passado em vez de comecar do zero
// a cada abertura do menu. Custo medido no PS4: ~0,15% de um
// nucleo e ~12 MB de RSS do processo python ja existente; o
// buffer sao 122 numeros, nada de processo novo nem coleta pesada
// (a telemetria completa continua so com a aba Sistema aberta).
Singleton {
    id: root
    property string networkName: ""
    property string cpuInfo: "--%"
    property string ramInfo: "--%"
    property real cpuPct: -1
    property real ramPct: -1
    // Historico continuo (ultimos 60s + 1 ponto pra rolagem do
    // Sparkline): buffer circular enxuto, array novo a 1 Hz e so
    // isso. Sobrevive a fechar/abrir o painel; so zera com a shell.
    property var cpuHist: []
    property var ramHist: []
    property string gpuInfo: ""
    property string batteryInfo: "--%"
    property int focusedWsId: -1
    property double lastWsAt: 0
    property var occupiedWs: ({})

    readonly property var batteryDevice: {
        const devs = UPower.devices ? UPower.devices.values : []
        for (const d of devs) if (d && d.isPresent && d.percentage > 0)
            return d
        return null
    }
    Process { id: netProc
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE,CONNECTION device status | awk -F: '$2==\"connected\" && $1!=\"tun\" && $1!=\"loopback\" {print $3; exit}'"]
        stdout: StdioCollector {
            onStreamFinished: root.networkName = text.trim() } }
    Process { id: sysProc
        // Sempre ligado (historico continuo), mesmo com o widget
        // de sistema oculto na barra: sem isso o grafico voltava
        // a nascer vazio pra quem esconde o widget.
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/bar-stats.py"]
        stdout: SplitParser { onRead: line => {
            try {
                const d = JSON.parse(line)
                if (d.cpu !== null && d.cpu !== undefined) {
                    root.cpuPct = d.cpu; root.cpuInfo = d.cpu + "%"
                    const h = root.cpuHist.slice(-60); h.push(d.cpu)
                    root.cpuHist = h
                }
                if (d.ram !== null && d.ram !== undefined) {
                    root.ramPct = d.ram; root.ramInfo = d.ram + "%"
                    const h = root.ramHist.slice(-60); h.push(d.ram)
                    root.ramHist = h
                }
                root.gpuInfo = d.gpu || ""
            } catch (e) {}
        } }
        onExited: sysRestart.restart() }
    Timer { id: sysRestart; interval: 2000
        onTriggered: sysProc.running = true }
    Process { id: batProc
        command: ["sh", "-c", "upower -d | awk '/percentage:/{print $2; exit}'"]
        stdout: StdioCollector {
            onStreamFinished: root.batteryInfo = text.trim() || "--%" } }
    Timer { interval: 15000; repeat: true; triggeredOnStart: true
        running: Config.widgetVisible("network")
        onTriggered: netProc.running = true }
    Timer { interval: 30000; repeat: true; triggeredOnStart: true
        running: Config.widgetVisible("battery")
            && root.batteryDevice === null
        onTriggered: batProc.running = true }
    Process {
        id: wsProc
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/ws-events.py"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line)
                    root.lastWsAt = Date.now()
                    root.focusedWsId = d.active
                    const occ = {}
                    for (const id of d.occupied) occ[id] = true
                    root.occupiedWs = occ
                } catch (e) {}
            }
        }
        onExited: wsRestart.restart()
    }
    Timer { id: wsRestart; interval: 2000
        onTriggered: wsProc.running = true }
    Timer { interval: 4000; running: true; repeat: true
        onTriggered: {
            if (root.lastWsAt > 0 && Date.now() - root.lastWsAt > 12000
                    && wsProc.running) {
                console.warn("[sirius:bar] ws-events sem heartbeat, religando")
                root.lastWsAt = Date.now()
                wsProc.running = false
                wsRestart.restart()
            }
        } }
}
