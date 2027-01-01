import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"
// Passo 5: toasts topo-direito + central agrupada por app com acoes.
// O NotificationServer so registra com as notificacoes da Sirius
// ligadas (Configuracoes -> Sistema); padrao desligado.
Item {
    id: root
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    // Multi-monitor: servidor de notificacoes so na barra host.
    property bool serviceHost: true
    property bool centerOpen: false
    property bool centerEnteredOnce: false
    onCenterOpenChanged: if (centerOpen) {
        centerEnteredOnce = true
        // Toast e central ocupam o mesmo canto: abrir a central
        // dispensa os toasts (continuam no historico dela).
        toasts = []; leavingToasts = []; deferredDismiss = []
    }
    property var history: []   // {app, summary, body, actions, notif, time}
    property var toasts: []
    property var leavingToasts: []
    property int nextToastId: 1
    // Anti-piscada: residente atualizado (bateria do KDE Connect
    // fecha e reabre a cada poucos segundos) nao reabre toast
    // nem som dentro da janela de silencio; update vai so pro
    // centro. Urgencia maior fura o silencio. Toast tambem tem
    // tempo minimo de exibicao pra closed rapido nao piscar.
    // Residente nao e so timeout 0: emissor que fecha a propria
    // notificacao antes do timeout do toast e reabre a mesma
    // (resumo/corpo iguais a menos dos numeros, ex. percentual)
    // tem a mesma assinatura, com qualquer expireTimeout.
    property var toastSilence: ({}) // chave -> {at, urgency, body, resident}
    readonly property int silenceMs: 10 * 60 * 1000
    readonly property int residentMs: 60 * 1000
    readonly property int minShowMs: 2500
    function normText(s) {
        return (s || "").replace(/\d+/g, "#").trim()
    }
    property var deferredDismiss: []
    Timer { id: deferTimer; interval: 500; repeat: true
        running: root.deferredDismiss.length > 0
        onTriggered: {
            const now = Date.now()
            const ready = root.deferredDismiss.filter(
                t => now - (t.shownAt || 0) >= root.minShowMs)
            root.deferredDismiss = root.deferredDismiss.filter(
                t => now - (t.shownAt || 0) < root.minShowMs)
            ready.forEach(t => root.dismissToast(t, true)) } }
    function dismissToast(item, force) {
        if (!item || leavingToasts.includes(item.uid)) return
        if (!force && item.shownAt
                && Date.now() - item.shownAt < minShowMs) {
            if (!deferredDismiss.includes(item))
                deferredDismiss = deferredDismiss.concat([item])
            return
        }
        leavingToasts = leavingToasts.concat([item.uid])
        // Rede de seguranca: toast em saida nunca vira fantasma
        // apagado preso; remove em 600ms mesmo se a animacao travar.
        // running ligado ao pending, sem restart: restart a cada
        // dispensa adiava a rede pra sempre no loop de piscada.
        const uid = item.uid
        if (!safetyTimer.pending.includes(uid))
            safetyTimer.pending = safetyTimer.pending.concat([uid])
    }
    Timer { id: safetyTimer; interval: 600; property var pending: []
        running: pending.length > 0
        onTriggered: { const uids = pending; pending = []
            toasts = toasts.filter(t => !uids.includes(t.uid))
            leavingToasts = leavingToasts.filter(uid => !uids.includes(uid)) } }
    function removeToast(item) {
        // Por uid, nunca por identidade: o modelData do delegate
        // e uma copia do objeto do array, entao t !== item nao
        // removia nada, o leaving limpava, o timer de timeout
        // dispensava de novo e o toast piscava pra sempre.
        toasts = toasts.filter(t => t.uid !== item.uid)
        leavingToasts = leavingToasts.filter(uid => uid !== item.uid)
    }
    function toggleCenter() { centerOpen = !centerOpen }
    // Historico agrupado por app: [{app, items:[...]}] na ordem do mais recente
    readonly property var grouped: {
        const groups = []; const byApp = {}
        for (const item of history) {
            if (!byApp[item.app]) { byApp[item.app] = { app: item.app, items: [] }; groups.push(byApp[item.app]) }
            byApp[item.app].items.push(item)
        }
        return groups
    }
    // Historico achatado por grupo (pra cabecalho sticky do ListView
    // via section): ordem dos grupos = mais recente primeiro.
    readonly property var flatHistory: {
        const out = []
        for (const g of grouped) for (const item of g.items) out.push(item)
        return out
    }
    function groupCount(app) {
        for (const g of grouped) if (g.app === app) return g.items.length
        return 0
    }
    IpcHandler {
        target: "sirius-notifications"
        function toggle(): void { root.toggleCenter() }
        function test(summary: string): void {
            root.push({ appName: "Sirius", summary: summary, body: I18n.tr("teste de toast/central"), actions: [] })
        }
    }
    function push(n) {
        // Teto de exibicao do toast: residente/timeout 0 (ex.:
        // bateria baixa do KDE Connect) nao fica preso na tela;
        // some do toast e continua no centro/historico.
        const expire = (n.expireTimeout !== undefined) ? n.expireTimeout : -1
        const cap = expire === 0 ? 30 : (expire > 0 ? Math.min(expire, 30) : 0)
        const now = Date.now()
        const urgency = (n.urgency !== undefined) ? n.urgency : 1
        const bodyNorm = normText(n.body || "")
        const key = (n.appName || "app") + "\n" + normText(n.summary || "")
        const item = { uid: nextToastId++, app: n.appName || "app",
            icon: n.appIcon || "",
            summary: n.summary || "", body: n.body || "",
            actions: n.actions || [], notif: n, capSeconds: cap,
            shownAt: now, key: key,
            time: Qt.formatDateTime(new Date(), "HH:mm") }
        const prev = toastSilence[key]
        const alreadyShowing = toasts.some(
            t => t.key === key && !leavingToasts.includes(t.uid))
        // Update de residente ja exibido/dispensado ha pouco:
        // silencioso. So fura se a urgencia subir. Vale pra
        // timeout 0, pra residente marcado pelo fechamento
        // precoce do emissor e pra reenvio identico (a menos
        // dos numeros) logo depois do anterior.
        const silent = prev && urgency <= prev.urgency && (
            (expire === 0 && now - prev.at < silenceMs)
            || (prev.resident && now - prev.at < residentMs)
            || (bodyNorm !== "" && bodyNorm === prev.body
                && now - prev.at < residentMs))
        if (n.closed) n.closed.connect(() => {
            // Fechamento pelo emissor antes do timeout do toast
            // marca residente: se reabrir a mesma em seguida, e
            // update, nao notificacao nova. Margem de 500ms pra
            // expiracao normal no limite nao virar residente.
            const limitSec = cap > 0
                ? (Config.notifTimeout > 0
                    ? Math.min(Config.notifTimeout, cap) : cap)
                : Config.notifTimeout
            const age = Date.now() - item.shownAt
            if (limitSec <= 0 || age < limitSec * 1000 - 500) {
                const entry = toastSilence[key] || {
                    at: item.shownAt, urgency: urgency, body: bodyNorm }
                entry.resident = true
                entry.at = Date.now()
                toastSilence[key] = entry
            }
            toasts.filter(t => t.notif === n)
                .forEach(t => dismissToast(t, false)) })
        history = [item].concat(history.filter(
            h => h.key !== key)).slice(0, 50)
        if (alreadyShowing || silent) {
            // Renova a janela a cada update: residente continuo
            // nunca reabre toast nem som; so volta a avisar
            // depois que parar de atualizar por um tempo.
            toastSilence[key] = { at: now,
                urgency: Math.max(urgency, prev ? prev.urgency : urgency),
                body: bodyNorm,
                resident: expire === 0 || (prev && prev.resident)
                    || (prev && bodyNorm !== "" && bodyNorm === prev.body) }
            return
        }
        toastSilence[key] = { at: now, urgency: urgency,
            body: bodyNorm, resident: expire === 0 }
        const keys = Object.keys(toastSilence)
        if (keys.length > 100) for (const k of keys)
            if (now - toastSilence[k].at >= silenceMs)
                delete toastSilence[k]
        // Central aberta ja mostra a notificacao: sem toast por cima.
        if (!Config.dnd && !centerOpen) {
            // Urgencia critica soa erro; comum, as duas notas do
            // motivo. Rajada agrupa dentro do servico de sons.
            Sounds.play(urgency >= 2 ? "dialog-error"
                : "message-new-instant")
            const next = [item].concat(toasts)
            // O 5o toast nao some de uma vez: sai animado como os
            // outros e o timer de saida remove (teto temporario 5).
            if (next.length > 4) dismissToast(next[next.length - 1])
            toasts = next.slice(0, 5)
        }
    }
    Loader {
        active: Config.notificationsEnabled && root.serviceHost
        sourceComponent: NotificationServer {
            keepOnReload: false
            actionsSupported: true
            bodySupported: true
            imageSupported: true
            onNotification: n => { n.tracked = true; root.push(n) }
        }
    }
    // Toasts
    PanelWindow {
        anchors.top: Config.notifPosition.startsWith("top")
        anchors.bottom: !Config.notifPosition.startsWith("top")
        anchors.right: Config.notifPosition.endsWith("right")
        anchors.left: !Config.notifPosition.endsWith("right")
        margins.top: Design.surfaceTop; margins.bottom: Design.surfaceTop
        margins.right: Design.surfaceSide; margins.left: Design.surfaceSide
        implicitWidth: Design.widthToast; implicitHeight: Math.max(1, toastCol.implicitHeight)
        visible: root.toasts.length > 0 && !root.centerOpen
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlurActive ? "sirius:toasts" : "siriusnoblur:" + "sirius:toasts".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        Column {
            id: toastCol; width: parent.width; spacing: 0
            Repeater {
                model: root.toasts
                Item {
                    id: toastItem
                    required property var modelData
                    required property int index
                    readonly property bool leaving: root.leavingToasts.includes(modelData.uid)
                    // Delegate recriado quando o array de toasts muda
                    // nao repete a animacao de entrada: toast que ja
                    // entrou nasce entrado, sem piscar.
                    property bool entered: Date.now() - modelData.shownAt
                        > Motion.enter + 3 * Motion.stagger
                    // Tempo decorrido real do toast: barra de tempo
                    // restante e dispensa leem o MESMO relogio, pausado
                    // no hover (nada de barra dessincronizada do timer).
                    // Nasce da idade real pra delegate recriado nao
                    // zerar a barra nem adiar a dispensa.
                    property real elapsedMs: Math.max(0,
                        Date.now() - modelData.shownAt)
                    width: Design.widthToast; height: leaving ? 0 : toastCard.height + Design.space8
                    Behavior on height { NumberAnimation { duration: Motion.exit
                        easing.type: Motion.easeExit } }
                    Component.onCompleted: entered = true
                    Timer { interval: Math.max(1, Motion.exit); running: parent.leaving
                        onTriggered: root.removeToast(parent.modelData) }
                    SiriusSurface {
                        id: toastCard
                        width: Design.widthToast
                        // Altura minima 96; corpo de ate 2 linhas nao some
                        height: Math.max(96, toastRow.implicitHeight + Design.space32)
                        radius: Design.radiusLg
                        opacity: parent.entered && !parent.leaving ? 1 : 0
                        scale: toastMa.pressed ? Motion.rowPressScale
                            : toastItem.entered && !toastItem.leaving ? 1 : Motion.exitScale
                        transform: Translate {
                            x: toastItem.entered && !toastItem.leaving ? 0 : Motion.toastShift
                            Behavior on x { SequentialAnimation {
                                PauseAnimation { duration: toastItem.entered && !toastItem.leaving
                                    ? Math.min(toastItem.index, 3) * Motion.stagger : 0 }
                                NumberAnimation {
                                    duration: toastItem.leaving ? Motion.exit : Motion.enter
                                    easing.type: toastItem.leaving ? Motion.easeExit : Motion.easeReveal
                                    easing.overshoot: toastItem.leaving ? 0 : Motion.overshoot } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: toastItem.entered && !toastItem.leaving
                                ? Math.min(toastItem.index, 3) * Motion.stagger : 0 }
                            NumberAnimation {
                                duration: toastItem.leaving ? Motion.exit : Motion.enter
                                easing.type: toastItem.leaving ? Motion.easeExit : Motion.easeOut } } }
                        Behavior on scale { NumberAnimation {
                            duration: toastMa.pressed ? Motion.press
                                : toastItem.leaving ? Motion.exit : Motion.hover
                            easing.type: Motion.easeSettle } }
                        RowLayout {
                            id: toastRow
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.top: parent.top; anchors.margins: Design.space16
                            spacing: Design.space12
                            Rectangle {
                                width: 44; height: 44; radius: Design.radiusMd
                                color: Design.surface2
                                Layout.alignment: Qt.AlignTop
                                Icon { anchors.centerIn: parent; glyph: "\uf0f3"
                                    font.pixelSize: Design.textTitle; color: Design.muted
                                    visible: toastIcon.status !== Image.Ready }
                                Image {
                                    id: toastIcon
                                    anchors.centerIn: parent; width: 28; height: 28
                                    fillMode: Image.PreserveAspectFit
                                    visible: status === Image.Ready
                                    source: modelData.icon
                                        ? Quickshell.iconPath(modelData.icon,
                                            "application-x-executable") : ""
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: Design.space4
                                RowLayout { Layout.fillWidth: true; spacing: Design.space8
                                    Label { text: modelData.app; color: Theme.primary
                                        font.pixelSize: Design.textCaption
                                        font.weight: Design.weightStrong
                                        elide: Text.ElideRight; Layout.fillWidth: true }
                                    Label { text: modelData.time; color: Design.faint
                                        font.pixelSize: Design.textCaption; tabular: true } }
                                Label { text: modelData.summary
                                    font.pixelSize: Design.textBodyLg
                                    font.weight: Design.weightLabel
                                    elide: Text.ElideRight; Layout.fillWidth: true }
                                Label { text: modelData.body; color: Design.muted
                                    font.pixelSize: Design.textSmall
                                    wrapMode: Text.WordWrap; maximumLineCount: 2
                                    elide: Text.ElideRight; Layout.fillWidth: true
                                    visible: text !== "" }
                                // Acoes como chips 28 no proprio toast
                                Row { spacing: Design.space8
                                    visible: modelData.actions && modelData.actions.length > 0
                                    Repeater { model: modelData.actions
                                        Rectangle { required property var modelData
                                            width: toastActLabel.implicitWidth + 24; height: 28
                                            radius: Design.radiusPill
                                            color: toastActMa.containsMouse ? Design.surface3 : Design.surface2
                                            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                            scale: toastActMa.pressed ? Motion.pressScale : 1
                                            Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                            Label { id: toastActLabel; anchors.centerIn: parent
                                                text: modelData.text || modelData.identifier || I18n.tr("ação")
                                                font.pixelSize: Design.textSmall
                                                font.weight: Design.weightLabel }
                                            MouseArea { id: toastActMa; anchors.fill: parent
                                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: modelData.invoke() } } } }
                            }
                        }
                        HoverHandler { id: toastHover
                            property real hoverMs: 0
                            property real hoverSince: 0
                            onHoveredChanged: {
                                if (hovered) hoverSince = Date.now()
                                else if (hoverSince > 0) {
                                    hoverMs += Date.now() - hoverSince
                                    hoverSince = 0
                                }
                            } }
                        Timer { interval: 200; repeat: true
                            running: (Config.notifTimeout > 0 || modelData.capSeconds > 0) && !toastItem.leaving
                            onTriggered: {
                                // Relogio real, nao soma nominal por
                                // disparo: sob carga o timer atrasa e
                                // somar 200ms por vez esticava o toast
                                // muito alem do timeout. Hover pausa.
                                const hoverNow = toastHover.hoverSince > 0
                                    ? Date.now() - toastHover.hoverSince : 0
                                toastItem.elapsedMs = Math.max(0,
                                    Date.now() - modelData.shownAt
                                    - toastHover.hoverMs - hoverNow)
                                const limit = modelData.capSeconds > 0
                                    ? (Config.notifTimeout > 0
                                        ? Math.min(Config.notifTimeout, modelData.capSeconds)
                                        : modelData.capSeconds)
                                    : Config.notifTimeout
                                if (!toastHover.hovered
                                        && toastItem.elapsedMs
                                        >= Math.max(limit * 1000, root.minShowMs))
                                    root.dismissToast(modelData, true)
                            } }
                        // Barra de tempo restante: duracao real de
                        // notifTimeout, congela no hover. Sem timeout
                        // (0), sem barra.
                        Rectangle { visible: Config.notifTimeout > 0
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: Design.space16; anchors.rightMargin: Design.space16
                            anchors.bottomMargin: Design.space8
                            height: 3; radius: 1.5; color: Design.hairline
                            Rectangle { height: parent.height; radius: 1.5
                                color: Theme.primary
                                width: parent.width * Math.max(0, Math.min(1,
                                    1 - toastItem.elapsedMs / Math.max(1, Config.notifTimeout * 1000))) } }
                        MouseArea { id: toastMa; anchors.fill: parent; hoverEnabled: true; z: -1
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => { if (mouse.button === Qt.RightButton) root.centerOpen = true
                                root.dismissToast(modelData, true) } }
                    }
                }
            }
        }
    }
    // Central
    PanelWindow {
        id: centerWin
        property var screenOverride: null
        screen: screenOverride
        anchors.top: true; anchors.right: true
        margins.top: Design.surfaceTop; margins.right: Design.surfaceSide
        implicitWidth: Design.widthHistory
        implicitHeight: root.history.length === 0 ? 360
            : Math.max(320, Math.min(640, 148 + historyList.contentHeight))
        Behavior on implicitHeight { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
        // Mapeada mesmo fechada, mascara vazia (ver Panel.qml).
        visible: true
        mask: Region { item: root.centerOpen || panel.opacity > 0.01 ? panel : null }
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlurActive ? "sirius:notifications" : "siriusnoblur:" + "sirius:notifications".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.centerOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Shortcut { sequence: "Escape"; enabled: root.centerOpen; onActivated: root.centerOpen = false }
        OutsideCatcher { active: root.centerOpen; onClicked: root.centerOpen = false }
        MorphSurface {
            id: panel
            surfaceName: "notifications"
            open: root.centerOpen; enteredOnce: root.centerEnteredOnce
            triggerX: root.triggerX
            originX: (centerWin.screen ? centerWin.screen.width : 1920)
                - Design.surfaceSide - centerWin.implicitWidth
            originY: centerWin.margins.top
            targetWidth: centerWin.implicitWidth
            targetHeight: centerWin.implicitHeight
            transformOriginX: Item.TopRight
            CloseButton { onTapped: root.centerOpen = false }
            ColumnLayout {
                anchors.fill: parent; anchors.margins: Design.panelPad; spacing: Design.space12
                opacity: panel.reveal
                transform: Translate { y: (1 - panel.reveal) * Motion.itemShift }
                RowLayout { Layout.rightMargin: 42; spacing: Design.space8
                    Label { text: I18n.tr("Notificações"); font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong; color: Design.ink }
                    Rectangle { visible: root.history.length > 0
                        width: countLabel.implicitWidth + 16; height: 22; radius: Design.radiusPill
                        color: Design.activeBg
                        Label { id: countLabel; anchors.centerIn: parent
                            text: root.history.length; font.pixelSize: Design.textCaption; font.bold: true
                            color: Theme.primary } }
                    Item { Layout.fillWidth: true }
                    Rectangle { width: dndRow.implicitWidth + 24; height: 30; radius: Design.radiusPill
                        color: Config.dnd ? Design.activeBgStrong : Design.surface2
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: dndMa.pressed ? Motion.pressScale : dndMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: dndMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                        Row { id: dndRow; anchors.centerIn: parent; spacing: Design.space6
                            Icon { glyph: Config.dnd ? "\uf1f6" : "\uf0f3"; font.pixelSize: Design.textCaption
                                color: Config.dnd ? Theme.primary : Design.muted
                                anchors.verticalCenter: parent.verticalCenter }
                            Label { text: I18n.tr("Não perturbe"); font.pixelSize: Design.textSmall
                                color: Config.dnd ? Theme.primary : Design.muted
                                font.weight: Config.dnd ? Design.weightLabel : Design.weightBody
                                anchors.verticalCenter: parent.verticalCenter } }
                        MouseArea { id: dndMa; anchors.fill: parent; hoverEnabled: true; enabled: root.centerOpen
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Config.set("dnd", !Config.dnd) } }
                }
                Label {
                    visible: !Config.notificationsEnabled
                    text: I18n.tr("As notificações da Sirius estão desligadas. Ligue em Configurações → Sistema para receber avisos aqui.")
                    color: Design.muted; font.pixelSize: Design.textSmall; wrapMode: Text.WordWrap; Layout.fillWidth: true
                }
                SiriusEmptyState {
                    visible: root.history.length === 0 && Config.notificationsEnabled
                    Layout.fillHeight: true
                    glyph: "\uf0f3"
                    text: I18n.tr("Tudo limpo por aqui")
                    subtitle: I18n.tr("Novas notificações aparecem aqui.")
                }
                ListView {
                    id: historyList
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; spacing: Design.space8; model: root.flatHistory
                    // Cabecalho de grupo sticky (L7): app + contagem +
                    // limpar grudam no topo ao rolar o grupo.
                    section.property: "app"
                    section.criteria: ViewSection.FullString
                    section.labelPositioning: ViewSection.CurrentLabelAtStart
                        | ViewSection.InlineLabels
                    section.delegate: Rectangle {
                        required property string section
                        width: historyList.width; height: 30
                        color: Theme.panelColor
                        Row { anchors.verticalCenter: parent.verticalCenter
                            spacing: Design.space8
                            Label { text: parent.parent.section; color: Theme.primary
                                font.pixelSize: Design.textSmall; font.weight: Design.weightStrong }
                            Label { text: root.groupCount(parent.parent.section) + ""
                                color: Design.faint; font.pixelSize: Design.textCaption; tabular: true }
                            Label { text: I18n.tr("limpar"); color: Design.muted
                                font.pixelSize: Design.textCaption
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.history = root.history.filter(
                                        h => h.app !== parent.parent.parent.section) } }
                        }
                    }
                    add: Transition { ParallelAnimation {
                        NumberAnimation { property: "opacity"; from: 0; to: 1
                            duration: Motion.content; easing.type: Motion.easeOut }
                        NumberAnimation { property: "scale"; from: Motion.exitScale; to: 1
                            duration: Motion.content; easing.type: Motion.easeSettle } } }
                    remove: Transition { ParallelAnimation {
                        NumberAnimation { property: "opacity"; to: 0
                            duration: Motion.exit; easing.type: Motion.easeExit }
                        NumberAnimation { property: "scale"; to: Motion.exitScale
                            duration: Motion.exit; easing.type: Motion.easeExit } } }
                    displaced: Transition { NumberAnimation { property: "y"
                        duration: Motion.content; easing.type: Motion.easeSettle } }
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: historyList.width
                        height: notifCol.implicitHeight + 32
                        radius: Design.radiusLg; color: Design.surface1
                        opacity: root.centerOpen ? 1 : 0
                        transform: Translate { x: root.centerOpen ? 0 : Motion.itemShift
                            Behavior on x { SequentialAnimation {
                                PauseAnimation { duration: root.centerOpen
                                    ? Math.min(index, 7) * Motion.stagger : 0 }
                                NumberAnimation { duration: root.centerOpen ? Motion.content : Motion.exit
                                    easing.type: Motion.easeSettle } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: root.centerOpen
                                ? Math.min(index, 7) * Motion.stagger : 0 }
                            NumberAnimation { duration: root.centerOpen ? Motion.content : Motion.exit
                                easing.type: Motion.easeOut } } }
                        Column {
                            id: notifCol
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.top: parent.top; anchors.margins: Design.space16
                            spacing: Design.space4
                            Row { spacing: Design.space8; width: parent.width
                                Label { text: modelData.summary; font.pixelSize: Design.textBodyLg
                                    font.weight: Design.weightLabel; elide: Text.ElideRight
                                    width: parent.width - 52 }
                                Label { text: modelData.time; color: Design.faint
                                    font.pixelSize: Design.textCaption; tabular: true } }
                            Label { text: modelData.body; color: Design.muted
                                font.pixelSize: Design.textSmall; lineHeight: 1.3
                                wrapMode: Text.WordWrap; maximumLineCount: 3
                                elide: Text.ElideRight; width: parent.width
                                visible: text !== "" }
                            Row { spacing: Design.space8
                                visible: modelData.actions && modelData.actions.length > 0
                                Repeater { model: modelData.actions
                                    Rectangle { required property var modelData
                                        width: actLabel.implicitWidth + 24; height: 28
                                        radius: Design.radiusPill
                                        color: actMa.containsMouse ? Design.surface3 : Design.surface2
                                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                        scale: actMa.pressed ? Motion.pressScale
                                            : actMa.containsMouse ? Motion.hoverScale : 1
                                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                        Label { id: actLabel; anchors.centerIn: parent
                                            text: modelData.text || modelData.identifier || I18n.tr("ação")
                                            font.pixelSize: Design.textSmall
                                            font.weight: Design.weightLabel }
                                        MouseArea { id: actMa; anchors.fill: parent
                                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: modelData.invoke() } } } }
                        }
                    }
                }
                RowLayout { visible: root.history.length > 0; Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Rectangle { width: clearLabel.implicitWidth + 28; height: 34; radius: Design.radiusPill
                        color: clearMa.containsMouse ? Design.activeBgStrong : Design.activeBg
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: clearMa.pressed ? Motion.pressScale : clearMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: clearMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                        Label { id: clearLabel; anchors.centerIn: parent
                            text: I18n.tr("Limpar tudo"); color: Theme.primary
                            font.pixelSize: Design.textSmall; font.weight: Design.weightLabel }
                        MouseArea { id: clearMa; anchors.fill: parent; hoverEnabled: true; enabled: root.centerOpen
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.history = [] } } }
            }
        }
    }
}
