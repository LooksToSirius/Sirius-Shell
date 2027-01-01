pragma Singleton
import Quickshell
import Quickshell.Io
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
    // Nome do dispositivo bluetooth conectado, so coletado se
    // algum widget bluetooth visivel pedir o nome (opt-in).
    property string bluetoothName: ""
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
    // Baterias reais (scripts/battery.py): notebook, dispositivos
    // USB/Bluetooth e celular via KDE Connect. Sem bateria real a
    // lista e vazia e a barra nao mostra icone nenhum: desktop sem
    // nada conectado nao ganha 0% fantasma do DisplayDevice.
    property var batteryDevices: []
    readonly property var batteryMain: {
        for (const d of batteryDevices) if (d.main) return d
        return null
    }
    // Quem aparece na barra: escolha da pessoa no menu de bateria
    // (persistida), senao automatico = notebook em destaque, ou o
    // dispositivo de menor carga num desktop. Escolhida sumiu da
    // lista: volta ao automatico ate ela reaparecer, sem apagar a
    // escolha.
    readonly property var batteryBarDevice: {
        const choice = Config.batteryBarChoice
        if (choice && choice !== "auto")
            for (const d of batteryDevices)
                if (d.id === choice) return d
        if (batteryMain) return batteryMain
        if (!Config.batteryShowDevices) return null
        let low = null
        for (const d of batteryDevices)
            if (!low || d.pct < low.pct) low = d
        return low
    }
    readonly property bool batteryHasAny: batteryBarDevice !== null
    readonly property string batteryInfo: batteryBarDevice
        ? batteryBarDevice.pct + "%" : ""
    // Compatibilidade: sons de bateria sao so do notebook.
    readonly property var batteryDevice: batteryMain
    function batteryGlyph(kind) {
        return ({ laptop: "\uf240", phone: "\uf10b",
                  tablet: "\uf10a", headphones: "\uf025",
                  headset: "\uf025", gamepad: "\uf11b",
                  keyboard: "\uf11c", mouse: "\uf245",
                  watch: "\uf017", ups: "\uf0e7" })[kind]
            || "\uf240"
    }
    property int focusedWsId: -1
    property double lastWsAt: 0
    property var occupiedWs: ({})
    // Geometria das janelas, so com o intellihide da barra ligado
    // (ws-events --windows). Desligado, fica vazio e nao custa nada.
    property var windows: []
    property var activeWsByScreen: ({})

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
                if (d.battery !== undefined)
                    root.batteryDevices = d.battery || []
            } catch (e) {}
        } }
        onExited: sysRestart.restart() }
    Timer { id: sysRestart; interval: 2000
        onTriggered: sysProc.running = true }
    Timer { interval: 15000; repeat: true; triggeredOnStart: true
        running: Config.barTypeVisible("network")
        onTriggered: netProc.running = true }
    Process { id: btNameProc
        command: ["sh", "-c",
            "bluetoothctl devices Connected | head -n 1 | cut -d' ' -f3-"]
        stdout: StdioCollector {
            onStreamFinished: root.bluetoothName = text.trim() } }
    Timer { interval: 15000; repeat: true; triggeredOnStart: true
        running: Config.anyWidgetOpt("bluetooth", "showName")
        onTriggered: btNameProc.running = true }
    Process {
        id: wsProc
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/ws-events.py"]
            .concat(Config.barAutohide === "intellihide"
                ? ["--windows"] : [])
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line)
                    root.lastWsAt = Date.now()
                    root.focusedWsId = d.active
                    const occ = {}
                    for (const id of d.occupied) occ[id] = true
                    root.occupiedWs = occ
                    if (d.windows !== undefined) {
                        root.windows = d.windows
                        root.activeWsByScreen = d.activeWs || {}
                    }
                } catch (e) {}
            }
        }
        onExited: wsRestart.restart()
    }
    // Ligar/desligar o intellihide religa o coletor no modo certo.
    Connections { target: Config
        function onBarAutohideChanged() {
            if (Config.barAutohide !== "intellihide") {
                root.windows = []; root.activeWsByScreen = {}
            }
            wsProc.running = false
            wsRestart.restart()
        } }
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
