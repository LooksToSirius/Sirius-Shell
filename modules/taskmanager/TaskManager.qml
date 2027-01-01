import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
// Gerenciador de tarefas estilo Windows: aplicativos com janela
// primeiro, segundo plano depois, finalizar/forcar com protecao
// aos criticos. Dados reais de /proc via scripts/tasks.py, 1 Hz
// so com a janela aberta (processo morre ao fechar).
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    property string query: ""
    property string sortKey: "cpu"      // cpu | mem | name
    property bool sortDesc: true
    property var snap: null
    property var rows: []
    // Linhas reusadas entre snapshots: mutar cpu/rss no objeto e
    // bumpar o tick reavalia so os rotulos, sem recriar delegate.
    property int rowsTick: 0
    property var entryCache: ({})
    property var selected: null
    property var pendingKill: null      // {proc, force, restart}
    property var expanded: ({})         // chave do grupo -> aberto
    property string notice: ""

    function toggle() { open = !open }
    onOpenChanged: {
        if (open) { enteredOnce = true; query = ""; searchInput.text = ""
            notice = ""; streamProc.running = true
            searchInput.forceActiveFocus() }
        else { streamProc.running = false; pendingKill = null }
    }
    // Mapeada mesmo fechada, mascara vazia: reabrir congelava
    // ~300ms remontando a cena (medido 2027-01-01).
    property bool prewarmed: false
    Timer { interval: 2600; running: true
        onTriggered: root.prewarmed = true }
    visible: root.prewarmed || open || bg.opacity > 0.01
    mask: Region { item: root.open || bg.opacity > 0.01 ? bg : null }
    anchors.top: true; anchors.left: true
    anchors.right: true; anchors.bottom: true
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive ? "sirius:tasks" : "siriusnoblur:tasks"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive
                                      : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open
        onActivated: root.pendingKill ? root.pendingKill = null
                                      : root.open = false }

    Process { id: streamProc
        command: ["python3", Quickshell.shellDir + "/scripts/tasks.py",
                  "stream"]
        stdout: SplitParser { onRead: data => {
            try { root.snap = JSON.parse(data); root.rebuild() }
            catch (e) {} } } }
    Process { id: killProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text) } catch (e) {}
            if (r.ok) root.notice = ""
            else if (r.error === "permission")
                root.notice = I18n.tr("Sem permissão para finalizar este processo.")
            else if (r.error === "gone")
                root.notice = I18n.tr("O processo já tinha terminado.")
            else if (r.error === "blocked")
                root.notice = I18n.tr("Este processo não pode ser finalizado.")
            else if (r.error === "protected")
                root.notice = I18n.tr("Processo crítico protegido.")
            else root.notice = I18n.tr("Não consegui finalizar o processo.")
        } } }

    // Nome amigavel/icone/janela: casa exe e cmdline com os appIds
    // abertos e com as entradas .desktop instaladas.
    function decorate(p) {
        const exeBase = (p.exe || "").split("/").pop().toLowerCase()
        const tops = ToplevelManager.toplevels.values || []
        let app = false, title = "", appId = ""
        for (const t of tops) {
            const id = (t.appId || "").toLowerCase()
            if (id && (id === exeBase || id.endsWith("." + exeBase)
                    || exeBase === id.split(".").pop()
                    || (p.cmd || "").toLowerCase().includes(id))) {
                app = true; title = t.title || ""; appId = id; break }
        }
        // Entrada .desktop e estatica: cache por exe+appId evita
        // varrer ~150 entradas pra cada um dos ~260 processos a
        // cada segundo (congelava ~270ms, medido 2027-01-01).
        const cacheKey = exeBase + "|" + appId
        let entry = root.entryCache[cacheKey]
        if (entry === undefined) {
            entry = null
            const apps = DesktopEntries.applications.values || []
            for (const a of apps) {
                const id = (a.id || "").replace(/\.desktop$/, "").toLowerCase()
                if (id === exeBase || id.endsWith("." + exeBase)
                        || (appId !== "" && (id === appId
                            || id.endsWith("." + appId)
                            || appId.endsWith("." + id)))) {
                    entry = a; break }
            }
            root.entryCache[cacheKey] = entry
        }
        return { pid: p.pid, ppid: p.ppid, name: p.name, exe: p.exe,
            cmd: p.cmd, rss: p.rss, cpu: p.cpu, starttime: p.starttime,
            protected: p.protected, app: app, title: title, appId: appId,
            label: entry ? entry.name : p.name,
            icon: entry ? entry.icon : "", entry: entry }
    }
    // Aplicativos agrupados por app (estilo Windows): uma linha por
    // aplicacao com CPU/memoria somadas e contagem; expandir mostra
    // os processos. Segundo plano continua individual.
    function rebuild() {
        if (!snap) return
        const q = query.toLowerCase()
        const all = snap.procs.map(decorate)
        const match = p => q === ""
            || (p.label + " " + p.name + " " + p.cmd + " " + p.pid)
                .toLowerCase().includes(q)
        const key = sortKey, desc = sortDesc ? -1 : 1
        const cmp = (a, b) => {
            if (key === "name")
                return desc * a.label.localeCompare(b.label)
            const d = key === "mem" ? a.rss - b.rss : a.cpu - b.cpu
            return desc * (d !== 0 ? d : a.label.localeCompare(b.label))
        }
        // agrupa os aplicativos; busca que casa so num filho mantem
        // o grupo (e abre expandido pra mostrar quem casou)
        const groups = {}
        const order = []
        for (const p of all) {
            if (!p.app) continue
            const gk = p.appId !== "" ? p.appId
                : (p.entry ? p.entry.id : p.label.toLowerCase())
            if (!groups[gk]) { groups[gk] = []; order.push(gk) }
            groups[gk].push(p)
        }
        let list = []
        for (const gk of order) {
            const kids = groups[gk]
            const visibleKids = kids.filter(match)
            if (visibleKids.length === 0) continue
            // principal: quem nao e filho de outro do grupo (dono da
            // janela); empate, o de maior memoria
            const pids = {}
            for (const k of kids) pids[k.pid] = true
            let main = kids[0]
            for (const k of kids)
                if (!pids[k.ppid] && (pids[main.ppid] || k.rss > main.rss))
                    main = k
            let cpu = 0, rss = 0, prot = false, title = "", entry = null
            for (const k of kids) {
                cpu += k.cpu; rss += k.rss
                if (k.protected) prot = true
                if (title === "" && k.title !== "") title = k.title
                if (!entry && k.entry) entry = k.entry
            }
            const open = q !== "" || expanded[gk] === true
            list.push({ group: true, child: false, app: true, key: gk,
                pid: main.pid, ppid: main.ppid, starttime: main.starttime,
                name: main.name, exe: main.exe, cmd: main.cmd,
                cpu: Math.round(cpu * 10) / 10, rss: rss,
                protected: prot, title: title, count: kids.length,
                expanded: open, label: entry ? entry.name : main.label,
                icon: entry ? entry.icon : main.icon, entry: entry })
            if (open && kids.length > 1) {
                const sorted = visibleKids.slice().sort(cmp)
                for (const k of sorted) {
                    k.group = false; k.child = true; k.key = gk
                    k.count = 1; k.expanded = false
                    list.push(k)
                }
            }
        }
        // ordena grupos entre si sem separar os filhos do pai
        const heads = list.filter(r => r.group).sort(cmp)
        const grouped = []
        for (const h of heads) {
            grouped.push(h)
            for (const r of list)
                if (r.child && r.key === h.key) grouped.push(r)
        }
        const bg = all.filter(p => !p.app && match(p)).sort(cmp)
        for (const p of bg) {
            p.group = false; p.child = false; p.key = ""
            p.count = 1; p.expanded = false
            grouped.push(p)
        }
        const rowId = r => r.group ? "g:" + r.key
            : "p:" + r.pid + ":" + r.starttime + (r.child ? ":c" : "")
        const oldById = {}
        for (const r of rows) oldById[rowId(r)] = r
        let sameSeq = rows.length === grouped.length
        const next = grouped.map((r, i) => {
            const old = oldById[rowId(r)]
            if (!old) { sameSeq = false; return r }
            if (rowId(rows[i]) !== rowId(r)) sameSeq = false
            old.cpu = r.cpu; old.rss = r.rss; old.count = r.count
            old.title = r.title; old.protected = r.protected
            old.expanded = r.expanded; old.label = r.label
            old.icon = r.icon; old.cmd = r.cmd
            return old
        })
        if (sameSeq) root.rowsTick++
        else rows = next
        if (selected) {
            const still = grouped.find(r => selected.group
                ? (r.group && r.key === selected.key)
                : (!r.group && r.pid === selected.pid
                    && r.starttime === selected.starttime))
            selected = still || null
        }
    }
    function toggleGroup(row) {
        const next = {}
        for (const k in expanded) next[k] = expanded[k]
        next[row.key] = !(expanded[row.key] === true)
        expanded = next
        rebuild()
    }
    onQueryChanged: rebuild()
    onSortKeyChanged: rebuild()
    onSortDescChanged: rebuild()

    function fmtMem(bytes) {
        if (bytes >= 1073741824)
            return (bytes / 1073741824).toFixed(1).replace(".", ",") + " GiB"
        return Math.round(bytes / 1048576) + " MiB"
    }
    // GPU: ocupacao so se o driver expoe; sem ela, VRAM rotulada
    // VRAM com usado/total embaixo -- nunca fingir ocupacao.
    function gpuValue() {
        const g = snap ? snap.gpu : null
        if (!g) return I18n.tr("indisponível")
        if (g.busy !== null && g.busy !== undefined) return g.busy + "%"
        if (g.vram_pct !== null && g.vram_pct !== undefined)
            return "VRAM " + Math.round(g.vram_pct) + "%"
        if (g.temp_c !== null && g.temp_c !== undefined)
            return g.temp_c.toFixed(0) + " °C"
        return I18n.tr("indisponível")
    }
    function gpuSub() {
        const g = snap ? snap.gpu : null
        if (!g) return ""
        const parts = []
        if (g.vram_total)
            parts.push("VRAM " + fmtMem(g.vram_used) + " / "
                       + fmtMem(g.vram_total))
        if (g.temp_c !== null && g.temp_c !== undefined)
            parts.push(g.temp_c.toFixed(0) + " °C")
        return parts.join(" · ")
    }
    function askKill(proc, force, restart) {
        pendingKill = { proc: proc, force: force, restart: restart }
    }
    function confirmKill() {
        const k = pendingKill; pendingKill = null
        if (!k) return
        const cmd = ["python3", Quickshell.shellDir + "/scripts/tasks.py",
            "kill", String(k.proc.pid), k.force ? "KILL" : "TERM",
            "--starttime", String(k.proc.starttime)]
        if (k.proc.protected) cmd.push("--confirmed")
        killProc.command = cmd; killProc.running = true
        if (k.restart && k.proc.entry) {
            const entry = k.proc.entry
            restartTimer.entry = entry; restartTimer.restart()
        }
        if (!k.force) { forceTimer.proc = k.proc; forceTimer.restart() }
    }
    Timer { id: restartTimer; interval: 1200; property var entry: null
        onTriggered: if (entry) Config.launchApp(entry) }
    // SIGTERM ignorado: oferece forcar, sem matar sozinho.
    Timer { id: forceTimer; interval: 3000; property var proc: null
        onTriggered: {
            if (!root.open || !proc) return
            const alive = root.rows.find(p => p.pid === proc.pid
                && p.starttime === proc.starttime)
            if (alive) root.askKill(alive, true, false)
        } }

    Rectangle {
        id: bg
        anchors.fill: parent; color: Theme.scrim
        opacity: root.open ? 1 : 0
        // Mesmo enter do card: com Motion.slow o scrim (tela cheia)
        // ainda estava clareando 140-160ms depois do card pronto.
        Behavior on opacity { NumberAnimation {
            duration: root.open ? Motion.enter : Motion.exit
            easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        MouseArea { anchors.fill: parent; onClicked: root.open = false }

        SiriusSurface {
            id: card
            width: Math.min(920, parent.width - 96)
            height: Math.min(660, parent.height - 120)
            anchors.centerIn: parent
            opacity: root.open ? 1 : 0
            scale: root.open ? 1
                : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
            Behavior on opacity { NumberAnimation {
                duration: root.open ? Motion.enter : Motion.exit
                easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
            Behavior on scale { NumberAnimation {
                duration: root.open ? Motion.enter : Motion.exit
                easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.open ? Motion.overshoot : 0 } }
            MouseArea { anchors.fill: parent }  // nao fecha clicando no card
            CloseButton { onTapped: root.open = false }

            ColumnLayout {
                anchors.fill: parent; anchors.margins: Design.panelPad
                spacing: Design.space12
                RowLayout { Layout.fillWidth: true; spacing: Design.space16
                    Label { text: I18n.tr("Gerenciador de tarefas")
                        font.pixelSize: Design.textHeading; font.weight: Design.weightStrong }
                    Rectangle { Layout.preferredWidth: 300; height: 40
                        radius: Design.radiusLg; color: Design.inset
                        RowLayout { anchors.fill: parent
                            anchors.leftMargin: Design.space14; anchors.rightMargin: Design.space14
                            spacing: Design.space8
                            Icon { glyph: "\uf002"; font.pixelSize: Design.textSmall
                                color: Design.muted }
                            TextInput { id: searchInput; Layout.fillWidth: true
                                verticalAlignment: TextInput.AlignVCenter
                                color: Design.ink
                                font.family: Config.fontFamily
                                font.pixelSize: Design.textBody
                                onTextChanged: root.query = text.trim()
                                Label { anchors.verticalCenter: parent.verticalCenter
                                    visible: opacity > 0.01
                                    opacity: searchInput.text === "" ? 1 : 0
                                    Behavior on opacity { NumberAnimation {
                                        duration: Motion.hover; easing.type: Motion.easeOut } }
                                    text: I18n.tr("Buscar processo")
                                    color: Design.muted; font.pixelSize: Design.textBody } } } }
                    Item { Layout.fillWidth: true } }
                // Topo: numeros reais do snapshot, 1 Hz com a janela aberta
                RowLayout { Layout.fillWidth: true; spacing: Design.space12
                    Repeater { model: [
                        { label: "CPU", value: root.snap
                            ? Math.round(root.snap.cpuTotal) + "%" : "—" },
                        { label: I18n.tr("Memória"), value: root.snap
                            ? root.fmtMem(root.snap.memUsed) + " / "
                              + root.fmtMem(root.snap.memTotal) : "—" },
                        { label: "GPU", value: root.gpuValue(),
                          sub: root.gpuSub() } ]
                        Rectangle { required property var modelData
                            Layout.fillWidth: true; height: 62
                            radius: Design.radiusMd; color: Design.surface1
                            border.width: 1; border.color: Design.hairline
                            ColumnLayout { anchors.centerIn: parent; spacing: Design.space2
                                Label { text: modelData.label
                                    font.pixelSize: Design.textCaption
                                    color: Design.muted
                                    Layout.alignment: Qt.AlignHCenter }
                                Label { text: modelData.value
                                    font.pixelSize: Design.textTitle
                                    font.weight: Design.weightStrong
                                    Layout.alignment: Qt.AlignHCenter }
                                Label { text: modelData.sub || ""
                                    visible: (modelData.sub || "") !== ""
                                    font.pixelSize: Design.textCaption
                                    color: Design.muted
                                    Layout.alignment: Qt.AlignHCenter } } } } }
                // Cabecalho ordenavel
                RowLayout { Layout.fillWidth: true; spacing: Design.space12
                    Layout.leftMargin: Design.space12; Layout.rightMargin: Design.space12
                    Repeater { model: [
                        { key: "name", label: I18n.tr("Nome"), w: 0 },
                        { key: "cpu", label: "CPU", w: 90 },
                        { key: "mem", label: I18n.tr("Memória"), w: 110 },
                        { key: "pid", label: "PID", w: 70 } ]
                        Item { required property var modelData
                            Layout.fillWidth: modelData.w === 0
                            Layout.preferredWidth: modelData.w; height: 24
                            Label { text: modelData.label
                                + (root.sortKey === modelData.key
                                    ? (root.sortDesc ? " ▾" : " ▴") : "")
                                font.pixelSize: Design.textCaption
                                font.weight: Design.weightStrong
                                color: Design.muted }
                            MouseArea { anchors.fill: parent
                                enabled: modelData.key !== "pid"
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.sortKey === modelData.key)
                                        root.sortDesc = !root.sortDesc
                                    else { root.sortKey = modelData.key
                                        root.sortDesc = modelData.key !== "name" }
                                } } } } }
                ListView {
                    id: list
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; model: root.rows; spacing: Design.space2
                    reuseItems: true
                    section.property: "app"
                    section.delegate: Label {
                        required property bool section
                        text: section ? I18n.tr("Aplicativos")
                                      : I18n.tr("Processos em segundo plano")
                        font.pixelSize: Design.textCaption
                        font.weight: Design.weightStrong; color: Design.muted
                        topPadding: Design.space10; bottomPadding: Design.space4; leftPadding: Design.space12 }
                    delegate: Rectangle {
                        required property var modelData
                        width: list.width; height: 44
                        radius: Design.radiusMd
                        color: root.selected
                            && (modelData.group
                                ? (root.selected.group
                                    && root.selected.key === modelData.key)
                                : (!root.selected.group
                                    && root.selected.pid === modelData.pid
                                    && root.selected.starttime
                                        === modelData.starttime))
                            ? Design.activeBg
                            : rowHover.hovered ? Design.surface2
                                               : "transparent"
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast
                            easing.type: Motion.easeOut } }
                        scale: rowMa.pressed ? Motion.rowPressScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: Motion.press; easing.type: Motion.easeSettle } }
                        HoverHandler { id: rowHover }
                        RowLayout { anchors.fill: parent; spacing: Design.space12
                            anchors.leftMargin: modelData.child ? 44 : 12
                            anchors.rightMargin: Design.space12
                            Icon { visible: modelData.group
                                    && modelData.count > 1
                                glyph: modelData.expanded
                                    ? "\uf078" : "\uf054"
                                color: Design.muted; font.pixelSize: Design.textCaption
                                Layout.preferredWidth: 16
                                horizontalAlignment: Text.AlignHCenter
                                MouseArea { anchors.fill: parent
                                    anchors.margins: -8
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleGroup(modelData) } }
                            Item { visible: modelData.group
                                    && modelData.count <= 1
                                Layout.preferredWidth: 16 }
                            Image { Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                sourceSize.width: 24; sourceSize.height: 24
                                visible: modelData.icon !== ""
                                source: modelData.icon !== ""
                                    ? Quickshell.iconPath(modelData.icon,
                                        "application-x-executable") : "" }
                            Icon { visible: modelData.icon === ""
                                glyph: modelData.app ? "\uf2d0" : "\uf013"
                                color: Design.muted; font.pixelSize: Design.textBodyLg
                                Layout.preferredWidth: 24
                                horizontalAlignment: Text.AlignHCenter }
                            ColumnLayout { Layout.fillWidth: true; spacing: 0
                                Label { text: modelData.label
                                    + (modelData.group && modelData.count > 1
                                        ? " (" + modelData.count + ")" : "")
                                    + (modelData.protected
                                        ? "  ·  " + I18n.tr("crítico") : "")
                                    font.pixelSize: Design.textBody
                                    font.weight: modelData.app
                                        ? Design.weightStrong : Design.weightBody
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true }
                                Label { visible: modelData.title !== ""
                                        || modelData.cmd !== ""
                                    text: !modelData.child
                                            && modelData.title !== ""
                                        ? modelData.title : modelData.cmd
                                    font.pixelSize: Design.textCaption
                                    color: Design.muted
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true } }
                            Label { Layout.preferredWidth: 90
                                text: (root.rowsTick, modelData.cpu.toFixed(1)
                                    .replace(".", ",") + "%")
                                font.pixelSize: Design.textBody }
                            Label { Layout.preferredWidth: 110
                                text: (root.rowsTick, root.fmtMem(modelData.rss)); tabular: true
                                font.pixelSize: Design.textBody }
                            Label { Layout.preferredWidth: 70
                                text: modelData.pid; tabular: true
                                font.pixelSize: Design.textBody
                                color: Design.muted } }
                        MouseArea { id: rowMa; anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selected = modelData } }
                }
                Label { visible: root.notice !== ""; text: root.notice
                    color: Design.danger; font.pixelSize: Design.textSmall }
                RowLayout { Layout.fillWidth: true; spacing: Design.space10
                    Repeater { model: [
                        { id: "kill", label: I18n.tr("Finalizar tarefa"),
                          danger: true },
                        { id: "restart", label: I18n.tr("Reiniciar aplicativo"),
                          danger: false },
                        { id: "folder",
                          label: I18n.tr("Abrir local do executável"),
                          danger: false } ]
                        Rectangle { required property var modelData
                            readonly property bool usable: root.selected
                                && (modelData.id === "kill"
                                    || (modelData.id === "restart"
                                        && root.selected.entry)
                                    || (modelData.id === "folder"
                                        && root.selected.exe !== ""))
                            height: 42; radius: Design.radiusMd
                            width: btnLabel.implicitWidth + 32
                            opacity: usable ? 1 : 0.4
                            Behavior on opacity { NumberAnimation {
                                duration: Motion.hover; easing.type: Motion.easeOut } }
                            color: modelData.danger ? Design.danger
                                : actMa.containsMouse && usable ? Design.surface3
                                : Design.surface2
                            Behavior on color { ColorAnimation {
                                duration: Motion.fast; easing.type: Motion.easeOut } }
                            scale: actMa.pressed && usable ? Motion.pressScale
                                : actMa.containsMouse && usable ? Motion.cardHoverScale : 1
                            Behavior on scale { NumberAnimation {
                                duration: actMa.pressed ? Motion.press : Motion.hover
                                easing.type: Motion.easeSettle } }
                            Label { id: btnLabel; anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: Design.textBody
                                font.weight: Design.weightStrong
                                color: modelData.danger
                                    ? Theme.background : Design.ink }
                            MouseArea { id: actMa; anchors.fill: parent
                                enabled: parent.usable; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.id === "kill")
                                        root.askKill(root.selected, false, false)
                                    else if (modelData.id === "restart")
                                        root.askKill(root.selected, false, true)
                                    else Quickshell.execDetached(
                                        ["xdg-open", root.selected.exe
                                            .split("/").slice(0, -1).join("/")
                                            || "/"])
                                } } } }
                    Item { Layout.fillWidth: true }
                    Label { text: (root.snap ? root.snap.procs.length : 0)
                            + " "
                            + I18n.tr("processos")
                        color: Design.muted
                        font.pixelSize: Design.textCaption } }
            }

            // Confirmacao: sempre antes de matar; critico avisa o estrago
            Rectangle {
                anchors.fill: parent; radius: Config.panelRadius
                color: Theme.scrim
                visible: opacity > 0.01
                opacity: root.pendingKill !== null ? 1 : 0
                Behavior on opacity { NumberAnimation {
                    duration: root.pendingKill !== null ? Motion.enter : Motion.exit
                    easing.type: root.pendingKill !== null ? Motion.easeOut : Motion.easeExit } }
                MouseArea { anchors.fill: parent
                    enabled: root.pendingKill !== null
                    onClicked: root.pendingKill = null }
                Rectangle { width: 440; height: confirmCol.implicitHeight + 40
                    anchors.centerIn: parent; radius: Design.radiusLg
                    color: Theme.panelColor
                    border.width: 1; border.color: Design.hairline
                    scale: root.pendingKill !== null ? 1 : Motion.revealScale
                    Behavior on scale { NumberAnimation {
                        duration: root.pendingKill !== null ? Motion.enter : Motion.exit
                        easing.type: root.pendingKill !== null ? Motion.easeReveal : Motion.easeExit
                        easing.overshoot: root.pendingKill !== null ? Motion.overshoot : 0 } }
                    MouseArea { anchors.fill: parent
                        enabled: root.pendingKill !== null }
                    ColumnLayout { id: confirmCol
                        anchors.fill: parent; anchors.margins: Design.space20; spacing: Design.space12
                        Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                            font.pixelSize: Design.textTitle
                            font.weight: Design.weightStrong
                            text: root.pendingKill
                                ? (root.pendingKill.force
                                    ? I18n.tr("Forçar o encerramento de")
                                    : I18n.tr("Finalizar"))
                                  + " " + root.pendingKill.proc.label
                                  + " (PID " + root.pendingKill.proc.pid + ")?"
                                : "" }
                        Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                            font.pixelSize: Design.textSmall
                            color: Design.muted
                            text: root.pendingKill
                                && root.pendingKill.proc.protected
                                ? I18n.tr("Processo crítico: encerrar pode derrubar a sessão, o áudio ou a própria Sirius.")
                                : root.pendingKill && root.pendingKill.force
                                ? I18n.tr("O processo ignorou o pedido de encerramento. Forçar pode perder dados não salvos.")
                                : I18n.tr("Trabalho não salvo neste processo pode ser perdido.") }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space10
                            Item { Layout.fillWidth: true }
                            Rectangle { height: 40; radius: Design.radiusMd
                                width: cancelLabel.implicitWidth + 28
                                color: cancelMa.containsMouse ? Design.surface3 : Design.surface2
                                Behavior on color { ColorAnimation {
                                    duration: Motion.fast; easing.type: Motion.easeOut } }
                                scale: cancelMa.pressed ? Motion.pressScale
                                    : cancelMa.containsMouse ? Motion.cardHoverScale : 1
                                Behavior on scale { NumberAnimation {
                                    duration: cancelMa.pressed ? Motion.press : Motion.hover
                                    easing.type: Motion.easeSettle } }
                                Label { id: cancelLabel
                                    anchors.centerIn: parent
                                    text: I18n.tr("Cancelar")
                                    font.pixelSize: Design.textBody }
                                MouseArea { id: cancelMa; anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.pendingKill = null } }
                            Rectangle { height: 40; radius: Design.radiusMd
                                width: okLabel.implicitWidth + 28
                                color: Design.danger
                                scale: okMa.pressed ? Motion.pressScale
                                    : okMa.containsMouse ? Motion.cardHoverScale : 1
                                Behavior on scale { NumberAnimation {
                                    duration: okMa.pressed ? Motion.press : Motion.hover
                                    easing.type: Motion.easeSettle } }
                                Label { id: okLabel
                                    anchors.centerIn: parent
                                    text: root.pendingKill
                                        && root.pendingKill.force
                                        ? I18n.tr("Forçar encerramento")
                                        : I18n.tr("Finalizar tarefa")
                                    font.pixelSize: Design.textBody
                                    font.weight: Design.weightStrong
                                    color: Theme.background }
                                MouseArea { id: okMa; anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.confirmKill() } } } } }
            }
        }
    }
}
