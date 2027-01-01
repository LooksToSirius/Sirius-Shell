import QtQuick
import QtQuick.Layouts
import Quickshell.Services.SystemTray
import "../theme"
import "../config"
import "../config/widgetopts.js" as WidgetOpts
// Pagina de ajustes de uma instancia da barra: formato por
// tipo, cor e escala, acoes de clique e scroll. Sem ajuste
// gravado, o widget segue o padrao de sempre.
ColumnLayout {
    id: editor
    property string widgetId: ""
    property string widgetType: ""
    property string widgetTitle: ""
    readonly property var opts: Config.widgetOpts(widgetId)
    Layout.fillWidth: true; spacing: Design.space12
    Label { text: I18n.tr("Ajustes do widget") + " · "
            + widgetTitle
        font.pixelSize: Design.textBody
        font.weight: Design.weightLabel }
    // Relogio: formato livre, 12/24h, data, segundos.
    ColumnLayout { visible: editor.widgetType === "clock"
        Layout.fillWidth: true; spacing: Design.space12
        SiriusChoiceRow { title: I18n.tr("Formato")
            current: editor.opts.clockMode || "global"
            model: [{id:"global",name:I18n.tr("Padrão")},
                {id:"24",name:I18n.tr("24 horas")},
                {id:"12",name:I18n.tr("12 horas")},
                {id:"free",name:I18n.tr("Formato livre")}]
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "clockMode", id) }
        WidgetTextRow { title: I18n.tr("Formato livre")
            visible: (editor.opts.clockMode || "global") === "free"
            value: editor.opts.clockFree || ""
            hint: I18n.tr("Formato Qt, por exemplo: ddd dd/MM HH:mm")
            onAccepted: v => Config.setWidgetOpt(
                editor.widgetId, "clockFree", v) }
        SiriusSwitchRow { title: I18n.tr("Mostrar data")
            visible: (editor.opts.clockMode || "global") !== "free"
            on: editor.opts.clockDate === undefined
                ? Config.clockShowDate : editor.opts.clockDate
            onTapped: Config.setWidgetOpt(editor.widgetId,
                "clockDate", !(editor.opts.clockDate === undefined
                    ? Config.clockShowDate : editor.opts.clockDate)) }
        SiriusSwitchRow { title: I18n.tr("Mostrar segundos")
            visible: (editor.opts.clockMode || "global") !== "free"
            on: editor.opts.clockSeconds === undefined
                ? Config.clockShowSeconds : editor.opts.clockSeconds
            onTapped: Config.setWidgetOpt(editor.widgetId,
                "clockSeconds",
                !(editor.opts.clockSeconds === undefined
                    ? Config.clockShowSeconds
                    : editor.opts.clockSeconds)) } }
    // Workspaces: estilo, quantidade, so ocupados.
    ColumnLayout { visible: editor.widgetType === "workspaces"
        Layout.fillWidth: true; spacing: Design.space12
        SiriusChoiceRow { title: I18n.tr("Estilo")
            current: editor.opts.wsStyle || "pill"
            model: [{id:"pill",name:I18n.tr("Pílula")},
                {id:"number",name:I18n.tr("Número")},
                {id:"dot",name:I18n.tr("Ponto")}]
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "wsStyle", id) }
        SiriusSliderRow { title: I18n.tr("Quantidade")
            min: 1; max: 10; step: 1
            value: editor.opts.wsCount || 10
            onChanged: v => Config.setWidgetOpt(
                editor.widgetId, "wsCount", Math.round(v)) }
        SiriusSwitchRow { title: I18n.tr("Só ocupados")
            on: !!editor.opts.wsOnlyOccupied
            onTapped: Config.setWidgetOpt(editor.widgetId,
                "wsOnlyOccupied", !editor.opts.wsOnlyOccupied) } }
    // Sistema: metricas e formato.
    ColumnLayout { visible: editor.widgetType === "system"
        Layout.fillWidth: true; spacing: Design.space12
        SiriusChoiceRow { title: I18n.tr("Formato")
            current: editor.opts.sysFormat || "full"
            model: [{id:"full",name:I18n.tr("Completo")},
                {id:"text",name:I18n.tr("Texto")},
                {id:"meter",name:I18n.tr("Medidor")},
                {id:"icon",name:I18n.tr("Ícone")}]
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "sysFormat", id) }
        SiriusSwitchRow { title: "CPU"
            on: editor.opts.sysCpu !== false
            onTapped: Config.setWidgetOpt(editor.widgetId,
                "sysCpu", editor.opts.sysCpu === false) }
        SiriusSwitchRow { title: "RAM"
            on: editor.opts.sysRam !== false
            onTapped: Config.setWidgetOpt(editor.widgetId,
                "sysRam", editor.opts.sysRam === false) }
        SiriusSwitchRow { title: "GPU"
            on: editor.opts.sysGpu !== false
            onTapped: Config.setWidgetOpt(editor.widgetId,
                "sysGpu", editor.opts.sysGpu === false) } }
    // Midia: capa, largura, titulo/artista.
    ColumnLayout { visible: editor.widgetType === "media"
        Layout.fillWidth: true; spacing: Design.space12
        SiriusSwitchRow { title: I18n.tr("Mostrar capa")
            on: editor.opts.mediaCover !== false
            onTapped: Config.setWidgetOpt(editor.widgetId,
                "mediaCover", editor.opts.mediaCover === false) }
        SiriusSliderRow { title: I18n.tr("Largura do texto")
            min: 60; max: 320; step: 10; unit: " px"
            value: editor.opts.mediaWidth || 140
            onChanged: v => Config.setWidgetOpt(
                editor.widgetId, "mediaWidth", Math.round(v)) }
        SiriusChoiceRow { title: I18n.tr("Texto")
            current: editor.opts.mediaFormat || "title"
            model: [{id:"title",name:I18n.tr("Título")},
                {id:"artist",name:I18n.tr("Artista")},
                {id:"both",name:I18n.tr("Artista e título")}]
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "mediaFormat", id) } }
    // Audio e bateria: percentual por instancia.
    SiriusSwitchRow { title: I18n.tr("Mostrar percentual")
        visible: editor.widgetType === "audio"
            || editor.widgetType === "battery"
        on: editor.opts.showPercent === undefined
            ? (editor.widgetType === "battery"
                ? Config.batteryShowPercent : false)
            : editor.opts.showPercent
        onTapped: Config.setWidgetOpt(editor.widgetId,
            "showPercent", !(editor.opts.showPercent === undefined
                ? (editor.widgetType === "battery"
                    ? Config.batteryShowPercent : false)
                : editor.opts.showPercent)) }
    // Rede e bluetooth: nome ou so icone.
    SiriusSwitchRow { title: I18n.tr("Mostrar nome")
        visible: editor.widgetType === "network"
            || editor.widgetType === "bluetooth"
        on: !!editor.opts.showName
        onTapped: Config.setWidgetOpt(editor.widgetId,
            "showName", !editor.opts.showName) }
    // Bandeja: tamanho e icone especifico oculto.
    ColumnLayout { visible: editor.widgetType === "tray"
        Layout.fillWidth: true; spacing: Design.space12
        SiriusSliderRow { title: I18n.tr("Tamanho dos ícones")
            min: 12; max: 28; step: 1; unit: " px"
            value: editor.opts.trayIconSize || 16
            onChanged: v => Config.setWidgetOpt(
                editor.widgetId, "trayIconSize", Math.round(v)) }
        Label { text: I18n.tr("Ícones da bandeja")
            font.pixelSize: Design.textBody
            font.weight: Design.weightLabel }
        Label { visible: SystemTray.items.values.length === 0
            text: I18n.tr("Nenhum ícone na bandeja agora.")
            font.pixelSize: Design.textCaption; color: Design.muted }
        Repeater { model: SystemTray.items
            delegate: SiriusSwitchRow {
                required property var modelData
                readonly property string trayKey:
                    String(modelData.id || modelData.title || "")
                title: String(modelData.title || modelData.id || "?")
                on: (editor.opts.trayHidden || [])
                    .indexOf(trayKey) < 0
                onTapped: {
                    const hidden = (editor.opts.trayHidden || [])
                        .slice()
                    const i = hidden.indexOf(trayKey)
                    if (i >= 0) hidden.splice(i, 1)
                    else hidden.push(trayKey)
                    Config.setWidgetOpt(editor.widgetId,
                        "trayHidden", hidden) } } } }
    // Texto livre e comando: largura maxima.
    SiriusSliderRow { title: I18n.tr("Largura máxima")
        visible: editor.widgetType === "text"
            || editor.widgetType === "command"
        min: 40; max: 480; step: 10; unit: " px"
        value: editor.opts.maxWidth || 220
        onChanged: v => Config.setWidgetOpt(
            editor.widgetId, "maxWidth", Math.round(v)) }
    // Widget declarativo: texto fixo ou saida de comando.
    ColumnLayout { visible: editor.widgetType === "command"
        Layout.fillWidth: true; spacing: Design.space12
        SiriusChoiceRow { title: I18n.tr("Modo")
            current: editor.opts.mode || "command"
            model: [{id:"command",name:I18n.tr("Comando")},
                {id:"text",name:I18n.tr("Texto")}]
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "mode", id) }
        WidgetTextRow { title: I18n.tr("Texto")
            visible: (editor.opts.mode || "command") === "text"
            value: editor.opts.text || ""
            onAccepted: v => Config.setWidgetOpt(
                editor.widgetId, "text", v) }
        WidgetTextRow { title: I18n.tr("Comando")
            visible: (editor.opts.mode || "command") === "command"
            value: editor.opts.command || ""
            hint: I18n.tr("A primeira linha da saída aparece na barra. Sem widget na barra, nada roda.")
            onAccepted: v => Config.setWidgetOpt(
                editor.widgetId, "command", v) }
        WidgetTextRow { title: I18n.tr("Rótulo")
            value: editor.opts.label || ""
            onAccepted: v => Config.setWidgetOpt(
                editor.widgetId, "label", v) }
        SiriusChoiceRow { title: I18n.tr("Intervalo de atualização")
            visible: (editor.opts.mode || "command") === "command"
            current: String(WidgetOpts.commandInterval(
                editor.opts.interval))
            model: [2, 5, 10, 30, 60, 300, 900, 3600].map(
                n => ({ id: String(n),
                    name: n < 60 ? n + " s" : (n / 60) + " min" }))
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "interval", parseInt(id)) }
        SiriusChoiceRow { title: I18n.tr("Tempo limite")
            visible: (editor.opts.mode || "command") === "command"
            current: String(WidgetOpts.commandTimeout(
                editor.opts.timeout))
            model: [1, 3, 5, 10, 30].map(
                n => ({ id: String(n), name: n + " s" }))
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "timeout", parseInt(id)) } }
    // Cor e escala por instancia (espacador nao desenha nada).
    ColumnLayout { visible: editor.widgetType !== "spacer"
        Layout.fillWidth: true; spacing: Design.space12
        SiriusSliderRow { title: I18n.tr("Escala")
            min: 70; max: 150; step: 5; unit: "%"
            value: editor.opts.scale || 100
            onChanged: v => Config.setWidgetOpt(
                editor.widgetId, "scale", Math.round(v)) }
        SiriusChoiceRow { title: I18n.tr("Cor")
            current: WidgetOpts.cleanColor(editor.opts.color || "")
                !== "" ? "custom" : "theme"
            model: [{id:"theme",name:I18n.tr("Tema")},
                {id:"custom",name:I18n.tr("Cor escolhida")}]
            onSelected: id => Config.setWidgetOpt(
                editor.widgetId, "color",
                id === "custom"
                    ? (WidgetOpts.cleanColor(
                        editor.opts.color || "") || "#7ee7e0")
                    : "") }
        ColorRow { title: I18n.tr("Cor escolhida")
            visible: WidgetOpts.cleanColor(
                editor.opts.color || "") !== ""
            value: WidgetOpts.cleanColor(editor.opts.color || "")
                || "#7ee7e0"
            onChanged: v => Config.setWidgetOpt(
                editor.widgetId, "color", v) } }
    // Acoes de clique e scroll deste widget.
    Label { text: I18n.tr("Ações")
        font.pixelSize: Design.textBody
        font.weight: Design.weightLabel }
    WidgetActionRow { title: I18n.tr("Clique esquerdo")
        widgetId: editor.widgetId; gesture: "left" }
    WidgetActionRow { title: I18n.tr("Clique direito")
        widgetId: editor.widgetId; gesture: "right" }
    WidgetActionRow { title: I18n.tr("Clique do meio")
        widgetId: editor.widgetId; gesture: "middle" }
    WidgetActionRow { title: I18n.tr("Rolar para cima")
        widgetId: editor.widgetId; gesture: "scrollUp" }
    WidgetActionRow { title: I18n.tr("Rolar para baixo")
        widgetId: editor.widgetId; gesture: "scrollDown" }
    WidgetTextRow { title: I18n.tr("Comando próprio ao clicar")
        value: editor.opts.clickCommand || ""
        hint: I18n.tr("Roda quando a ação do gesto é Comando próprio.")
        onAccepted: v => Config.setWidgetOpt(
            editor.widgetId, "clickCommand", v) }
    SiriusSwitchRow { title: I18n.tr("Restaurar ajustes deste widget")
        on: false
        onTapped: Config.resetWidgetSettings(editor.widgetId) } }

