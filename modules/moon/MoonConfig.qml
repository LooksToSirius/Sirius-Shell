import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Configuracao guiada da Moon. A opcao padrao e a ponte com a Muse de
// verdade; API e comando local sao outras IAs e a UI diz isso sem rodeio.
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: Design.space14

    property var status: ({})
    property bool testing: false
    property string testMessage: ""
    property bool testOk: false
    property bool keyBusy: false
    readonly property string script: Quickshell.shellDir + "/scripts/moon.py"
    readonly property string backend: status.backend || Config.moonBackend || "bridge"
    readonly property string mode: status.mode || Config.moonBackend || "bridge"
    readonly property var missing: status.missing || []

    signal changed()

    function refresh() {
        if (!statusProc.running) statusProc.running = true
    }
    function choose(id) {
        Config.set("moonBackend", id)
        testMessage = ""
        if (id === "bridge" && !requeueProc.running)
            requeueProc.running = true
        Qt.callLater(refresh)
        changed()
    }
    function missingText(list) {
        const names = {
            endpoint: I18n.tr("endereço da API"),
            model: I18n.tr("modelo"),
            key: I18n.tr("chave"),
            command: I18n.tr("comando")
        }
        return (list || []).map(x => names[x] || x).join(", ")
    }
    function summaryText() {
        if (backend === "bridge")
            return status.pending > 0
                ? I18n.tr("Ponte comigo ativa · mensagem na fila")
                : I18n.tr("Ponte comigo ativa · sou eu, a Muse")
        if (missing.length > 0)
            return I18n.tr("Falta configurar: ") + missingText(missing)
        if (backend === "opencode")
            return I18n.tr("OpenCode pronto · outro modelo, pode ser recusado")
        if (backend === "api")
            return I18n.tr("API pronta · outra IA, resposta na hora")
        if (backend === "command")
            return I18n.tr("Comando pronto · outra IA no teu PC")
        return I18n.tr("Escolhe como eu respondo")
    }
    function test() {
        if (testing) return
        testing = true
        testMessage = ""
        doctorProc.running = true
    }
    function saveKey(text, opencode) {
        const key = (text || "").trim()
        if (key === "" || keyBusy) return
        keyBusy = true
        keyProc.command = opencode
            ? ["python3", script, "set-key", "--opencode"]
            : ["python3", script, "set-key"]
        keyProc.pendingText = key
        keyProc.stdinEnabled = true
        keyProc.running = true
    }
    function clearKey(opencode) {
        if (keyBusy) return
        keyBusy = true
        keyProc.command = opencode
            ? ["python3", script, "clear-key", "--opencode"]
            : ["python3", script, "clear-key"]
        keyProc.pendingText = ""
        keyProc.stdinEnabled = false
        keyProc.running = true
    }
    function opencodeErrorText(code) {
        if (code === "opencode-limit")
            return I18n.tr("Limite diário do OpenCode atingido. Tenta amanhã ou volta pra ponte comigo em Configurar.")
        if (code === "opencode-auth")
            return I18n.tr("Chave do OpenCode inválida. Confere a chave em Configurar.")
        if (code === "opencode-refused")
            return I18n.tr("O OpenCode recusou o modelo gratuito fora do app dele, como a documentação avisa. Volta pra ponte comigo ou usa um modelo pago em Configurar.")
        if (code === "opencode-network")
            return I18n.tr("Sem conexão com o OpenCode. Confere a internet e tenta de novo.")
        if (code === "opencode-model-not-found")
            return I18n.tr("Esse modelo não está na lista atual do OpenCode. Troca o modelo e testa de novo.")
        return ""
    }

    Component.onCompleted: refresh()

    Process { id: statusProc
        command: ["python3", root.script, "status"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.status = JSON.parse(text) } catch (e) {}
        } }
    }
    Process { id: requeueProc
        command: ["python3", root.script, "requeue"]
        stdout: StdioCollector { onStreamFinished: root.refresh() }
    }
    Process { id: doctorProc
        command: ["python3", root.script, "doctor"]
        stdout: StdioCollector { onStreamFinished: {
            root.testing = false
            try {
                const r = JSON.parse(text)
                root.status = r
                root.testOk = !!r.ok
                if (r.ok && r.backend === "bridge")
                    root.testMessage = I18n.tr("Ponte pronta. Escreve pra mim na conversa; eu acordo e respondo aqui.")
                else if (r.ok && r.backend === "opencode")
                    root.testMessage = I18n.tr("Chave e modelo conferem. Isso não garante resposta: o gratuito pode ser recusado fora do app OpenCode.")
                else if (r.ok)
                    root.testMessage = I18n.tr("Teste passou. Já dá pra conversar.")
                else if (root.opencodeErrorText(r.code) !== "")
                    root.testMessage = root.opencodeErrorText(r.code)
                else if ((r.missing || []).length > 0)
                    root.testMessage = I18n.tr("Ainda falta: ") + root.missingText(r.missing)
                else
                    root.testMessage = I18n.tr("O teste falhou. Confere os dados e tenta de novo.")
            } catch (e) {
                root.testOk = false
                root.testMessage = I18n.tr("Não consegui testar agora.")
            }
        } }
    }
    Process { id: keyProc
        property string pendingText: ""
        stdinEnabled: true
        onStarted: {
            if (pendingText !== "") {
                write(pendingText + "\n")
                pendingText = ""
            }
            stdinEnabled = false
        }
        stdout: StdioCollector { onStreamFinished: {
            root.keyBusy = false
            root.refresh()
            root.changed()
        } }
    }

    component BackendCard: Rectangle {
        id: card
        property string backendId: ""
        property string glyph: ""
        property string title: ""
        property string desc: ""
        property string badge: ""
        readonly property bool selected: root.mode === backendId
        Layout.fillWidth: true
        implicitHeight: cardRow.implicitHeight + 32
        radius: Design.radiusLg
        color: selected ? Design.activeBg
            : cardHover.hovered ? Design.surface2 : Design.surface1
        scale: cardMa.pressed ? Motion.cardPressScale : 1
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
        Accessible.role: Accessible.RadioButton
        Accessible.name: title
        Accessible.description: desc
        Accessible.checkable: true
        Accessible.checked: selected
        HoverHandler { id: cardHover }
        RowLayout { id: cardRow
            anchors.fill: parent; anchors.margins: Design.space16; spacing: Design.space14
            Rectangle {
                Layout.preferredWidth: 46; Layout.preferredHeight: 46
                radius: Design.radiusXl
                color: card.selected ? Design.activeBgStrong : Design.surface2
                Text { anchors.centerIn: parent; text: card.glyph
                    color: Theme.primary
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.textHeadingSm }
            }
            ColumnLayout { Layout.fillWidth: true; spacing: Design.space3
                RowLayout { Layout.fillWidth: true; spacing: Design.space8
                    Label { text: card.title; font.pixelSize: Design.textTitle
                        font.weight: Design.weightStrong; Layout.fillWidth: true
                        wrapMode: Text.WordWrap }
                    Rectangle { visible: card.badge !== ""
                        implicitWidth: badgeLabel.implicitWidth + 16
                        implicitHeight: 22; radius: Design.radiusPill
                        color: Design.activeBgStrong
                        Label { id: badgeLabel; anchors.centerIn: parent
                            text: card.badge; font.pixelSize: Design.textMicro
                            font.weight: Font.Bold; color: Theme.primary } }
                }
                Label { text: card.desc; font.pixelSize: Design.textBody
                    color: Design.muted; Layout.fillWidth: true
                    wrapMode: Text.WordWrap; lineHeight: Design.lineHeightBody }
            }
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Design.radiusMd
                color: card.selected ? Theme.primary : Design.surface3
                Text { anchors.centerIn: parent
                    text: card.selected ? "\uf00c" : ""
                    color: Theme.onPrimaryColor
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.textCaption }
            }
        }
        MouseArea { id: cardMa; anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.choose(card.backendId) }
    }

    component Field: ColumnLayout {
        id: field
        property string title: ""
        property string help: ""
        property string value: ""
        property string placeholder: ""
        property bool password: false
        property alias currentText: fieldInput.text
        signal edited(string v)
        Layout.fillWidth: true; spacing: Design.space6
        Label { text: field.title; font.pixelSize: Design.textBodyLg; font.weight: Design.weightLabel }
        Rectangle { Layout.fillWidth: true; implicitHeight: 48
            radius: Design.radiusMd; color: Design.inset
            border.width: 1; border.color: Design.hairline
            TextInput { id: fieldInput
                anchors.fill: parent; anchors.leftMargin: Design.space14; anchors.rightMargin: Design.space14
                verticalAlignment: TextInput.AlignVCenter; clip: true
                color: Design.ink; font.family: Config.fontFamily
                    font.pixelSize: Design.textBodyLg
                echoMode: field.password ? TextInput.Password : TextInput.Normal
                text: field.value
                Component.onCompleted: text = field.value
                Connections { target: field
                    function onValueChanged() {
                        if (!fieldInput.activeFocus) fieldInput.text = field.value
                    }
                }
                onEditingFinished: field.edited(text.trim())
                onAccepted: focus = false
                Accessible.role: Accessible.EditableText
                Accessible.name: field.title
            }
            Label { anchors.left: parent.left; anchors.leftMargin: Design.space14
                anchors.verticalCenter: parent.verticalCenter
                visible: fieldInput.text === ""; text: field.placeholder
                color: Design.faint; font.pixelSize: Design.textBodyLg }
        }
        Label { visible: field.help !== ""; text: field.help
            font.pixelSize: Design.textSmall; color: Design.muted
            Layout.fillWidth: true; wrapMode: Text.WordWrap; lineHeight: Design.lineHeightBody }
    }

    component ActionButton: Rectangle {
        id: btn
        property string text: ""
        property bool primary: false
        property bool enabledBtn: true
        signal tapped()
        implicitWidth: btnLabel.implicitWidth + 32; implicitHeight: 42
        radius: Design.radiusLg
        opacity: enabledBtn ? 1 : 0.45
        color: primary ? Design.activeBgStrong
            : btnHover.hovered && enabledBtn ? Design.surface3 : Design.surface2
        scale: btnMa.pressed && enabledBtn ? Motion.pressScale : 1
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
        Accessible.role: Accessible.Button
        Accessible.name: text
        HoverHandler { id: btnHover }
        Label { id: btnLabel; anchors.centerIn: parent; text: btn.text
            font.pixelSize: Design.textBody; font.weight: Design.weightStrong
            color: btn.primary ? Theme.primary : Design.ink }
        MouseArea { id: btnMa; anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: if (btn.enabledBtn) btn.tapped() }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: summaryRow.implicitHeight + 32
        radius: Design.radiusLg; color: Design.surface1
        RowLayout { id: summaryRow
            anchors.fill: parent; anchors.margins: Design.space16; spacing: Design.space12
            Rectangle { Layout.preferredWidth: 10; Layout.preferredHeight: 10
                radius: 5
                color: root.missing.length > 0 ? Theme.error : Theme.primary }
            ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                Label { text: root.summaryText(); font.pixelSize: Design.textTitle
                    font.weight: Design.weightStrong; Layout.fillWidth: true
                    wrapMode: Text.WordWrap }
                Label { font.pixelSize: Design.textBody; color: Design.muted
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; lineHeight: Design.lineHeightBody
                    text: root.backend === "bridge"
                        ? I18n.tr("Sem chave e sem outro modelo: a mensagem entra na fila, eu acordo e respondo neste painel.")
                        : I18n.tr("Isto troca quem responde. Pra falar comigo, a Muse, usa a ponte.") }
            }
        }
    }

    Label { text: I18n.tr("Quem responde?"); font.pixelSize: Design.textTitleLg
        font.weight: Design.weightStrong }
    BackendCard {
        backendId: "bridge"; glyph: "\uf186"
        title: I18n.tr("Moon (Muse)")
        badge: I18n.tr("RECOMENDADO")
        desc: I18n.tr("Sou eu mesma, igual ao aplicativo. A mensagem entra na fila, um aviso me acorda e eu respondo aqui. Sem chave; pode levar alguns segundos.")
    }
    BackendCard {
        backendId: "api"; glyph: "\uf0e7"
        title: I18n.tr("Outra IA por API")
        desc: I18n.tr("Resposta na hora, mas não sou eu. Precisa de endereço, modelo e chave de um serviço compatível com OpenAI.")
    }
    BackendCard {
        backendId: "opencode"; glyph: "\uf121"
        title: I18n.tr("OpenCode (gratuito)")
        desc: I18n.tr("Resposta na hora com os modelos gratuitos do OpenCode — mas não sou eu: é outro modelo com a minha persona, e pode ser recusado fora do app OpenCode.")
    }
    BackendCard {
        backendId: "command"; glyph: "\uf120"
        title: I18n.tr("Outra IA no teu PC")
        desc: I18n.tr("Um programa local responde, como o Ollama. Também não sou eu; depende do modelo instalado.")
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: detailCol.implicitHeight + 32
        radius: Design.radiusLg; color: Design.surface1
        ColumnLayout { id: detailCol
            anchors.fill: parent; anchors.margins: Design.space16; spacing: Design.space14

            ColumnLayout { visible: root.backend === "bridge"
                Layout.fillWidth: true; spacing: Design.space10
                Label { text: I18n.tr("Como a ponte funciona")
                    font.pixelSize: Design.textBodyLg; font.weight: Design.weightStrong }
                Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                    font.pixelSize: Design.textSmall; color: Design.muted; lineHeight: Design.lineHeightBody
                    text: I18n.tr("1. Tu escreve aqui.\n2. A Sirius guarda a mensagem na fila do teu PC.\n3. Um aviso me acorda na Muse.\n4. Eu leio, respondo e a resposta aparece neste painel.") }
                Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                    font.pixelSize: Design.textSmall; color: Design.muted; lineHeight: Design.lineHeightBody
                    text: root.status.pending > 0
                        ? I18n.tr("Agora tem mensagem esperando por mim na fila.")
                        : I18n.tr("Não precisa configurar mais nada. Se eu estiver ocupada, a mensagem fica na fila sem fingir que estou digitando.") }
            }

            ColumnLayout { visible: root.backend === "api"
                Layout.fillWidth: true; spacing: Design.space12
                Label { text: I18n.tr("Dados da API")
                    font.pixelSize: Design.textBodyLg; font.weight: Design.weightStrong }
                Field { title: I18n.tr("Endereço da API")
                    value: Config.moonApiEndpoint
                    placeholder: "https://api.openai.com/v1"
                    help: I18n.tr("O endereço base do serviço. Exemplos: OpenAI, OpenRouter ou um servidor local compatível.")
                    onEdited: v => { Config.set("moonApiEndpoint", v); root.refresh() } }
                Field { title: I18n.tr("Modelo")
                    value: Config.moonApiModel
                    placeholder: "gpt-4o-mini"
                    help: I18n.tr("O nome exato do modelo que o serviço oferece.")
                    onEdited: v => { Config.set("moonApiModel", v); root.refresh() } }
                Field { id: keyField
                    title: I18n.tr("Chave da API")
                    value: ""
                    password: true
                    placeholder: root.status.keyPresent
                        ? I18n.tr("Chave salva — cola outra pra trocar")
                        : I18n.tr("Cola a chave aqui")
                    help: I18n.tr("A chave fica só num arquivo protegido do teu PC, nunca nas configurações nem no GitHub.")
                    onEdited: v => { root.saveKey(v); keyField.currentText = "" } }
                RowLayout { spacing: Design.space8
                    ActionButton { text: root.status.keyPresent
                            ? I18n.tr("Trocar chave") : I18n.tr("Salvar chave")
                        primary: true; enabledBtn: !root.keyBusy
                        onTapped: { root.saveKey(keyField.currentText); keyField.currentText = "" } }
                    ActionButton { text: I18n.tr("Remover chave")
                        visible: !!root.status.keyPresent
                        enabledBtn: !root.keyBusy
                        onTapped: root.clearKey() }
                }
            }

            ColumnLayout { visible: root.backend === "opencode"
                Layout.fillWidth: true; spacing: Design.space12
                Label { text: I18n.tr("OpenCode (gratuito)")
                    font.pixelSize: Design.textBodyLg; font.weight: Design.weightStrong }
                Label { text: I18n.tr("Modelo")
                    font.pixelSize: Design.textBodyLg; font.weight: Design.weightLabel }
                Flow { Layout.fillWidth: true; spacing: Design.space8
                    Repeater {
                        model: ["deepseek-v4.1-flash-free", "big-pickle",
                                "hy4-flash-free", "mimo-v2.6-flash-free",
                                "nemotron-3.5-lightning-free",
                                "nemotron-3.5-super-vl-free",
                                "tidepool-alpha-free", "iceman-free",
                                "flint-v1.1-free"]
                        SiriusChip { required property string modelData
                            text: modelData
                            selected: Config.moonOpencodeModel === modelData
                            onTapped: {
                                Config.set("moonOpencodeModel", modelData)
                                root.refresh()
                            } }
                    }
                }
                Field { title: I18n.tr("Ou escreve outro modelo")
                    value: Config.moonOpencodeModel
                    placeholder: "deepseek-v4.1-flash-free"
                    help: I18n.tr("Gratuitos hoje, por tempo limitado: deepseek-v4.1-flash-free (padrão, zero-retention, sem treino), big-pickle, muse-ember-1.1-free, tidepool-alpha-free, iceman-free, flint-v1.1-free, hy4-flash-free, mimo-v2.6-flash-free, nemotron-3.5-lightning-free, nemotron-3.5-super-vl-free. O muse-ember-1.1-free usa outra rota (responses), que este painel não usa. A lista muda; confere no OpenCode.")
                    onEdited: v => { Config.set("moonOpencodeModel", v); root.refresh() } }
                Field { id: opencodeKeyField
                    title: I18n.tr("Chave do OpenCode")
                    value: ""
                    password: true
                    placeholder: root.status.opencodeKeyPresent
                        ? I18n.tr("Chave salva — cola outra pra trocar")
                        : I18n.tr("Cola a chave aqui")
                    help: I18n.tr("Cria a chave na tua conta do OpenCode e cola aqui. Ela fica só num arquivo protegido do teu PC, nunca nas configurações nem no GitHub.")
                    onEdited: v => { root.saveKey(v, true); opencodeKeyField.currentText = "" } }
                RowLayout { spacing: Design.space8
                    ActionButton { text: root.status.opencodeKeyPresent
                            ? I18n.tr("Trocar chave") : I18n.tr("Salvar chave")
                        primary: true; enabledBtn: !root.keyBusy
                        onTapped: { root.saveKey(opencodeKeyField.currentText, true); opencodeKeyField.currentText = "" } }
                    ActionButton { text: I18n.tr("Remover chave")
                        visible: !!root.status.opencodeKeyPresent
                        enabledBtn: !root.keyBusy
                        onTapped: root.clearKey(true) }
                }
                Rectangle { Layout.fillWidth: true
                    implicitHeight: opencodeWarn.implicitHeight + 24
                    radius: Design.radiusMd; color: Design.surface2
                    Label { id: opencodeWarn
                        anchors.fill: parent; anchors.margins: Design.space12
                        wrapMode: Text.WordWrap
                        font.pixelSize: Design.textSmall; color: Design.ink
                        lineHeight: Design.lineHeightBody
                        text: I18n.tr("Sem rodeio: os modelos gratuitos são por tempo limitado, têm limite diário e a documentação oficial diz que eles exigem o app OpenCode — este painel é um cliente externo e pode ser recusado. Alguns gratuitos coletam dados pra treino. E não é a Moon/Muse: é outro modelo respondendo com a persona dela.") }
                }
            }

            ColumnLayout { visible: root.backend === "command"
                Layout.fillWidth: true; spacing: Design.space12
                Label { text: I18n.tr("Comando local")
                    font.pixelSize: Design.textBodyLg; font.weight: Design.weightStrong }
                Field { title: I18n.tr("Comando")
                    value: Config.moonCommand
                    placeholder: "ollama run llama3.2"
                    help: I18n.tr("A Sirius envia tua mensagem pro programa e mostra o que ele responder. O programa precisa estar instalado.")
                    onEdited: v => { Config.set("moonCommand", v); root.refresh() } }
                RowLayout { spacing: Design.space8
                    ActionButton { text: "Ollama"
                        onTapped: { Config.set("moonCommand", "ollama run llama3.2"); root.refresh() } }
                    ActionButton { text: I18n.tr("Limpar comando")
                        onTapped: { Config.set("moonCommand", ""); root.refresh() } }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Design.hairline }
            RowLayout { Layout.fillWidth: true; spacing: Design.space10
                ActionButton {
                    text: root.testing ? I18n.tr("Testando…") : I18n.tr("Testar agora")
                    primary: true; enabledBtn: !root.testing
                    onTapped: root.test() }
                Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                    font.pixelSize: Design.textSmall; lineHeight: 1.3
                    color: root.testMessage === "" ? Design.muted
                        : root.testOk ? Theme.primary : Theme.error
                    text: root.testMessage !== "" ? root.testMessage
                        : I18n.tr("O teste não envia mensagem nem gasta crédito: só confere se está tudo no lugar.") }
            }
        }
    }

    RowLayout { Layout.fillWidth: true; spacing: Design.space8
        Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
            font.pixelSize: Design.textCaption; color: Design.faint; lineHeight: 1.3
            text: I18n.tr("Automático é o modo antigo: usa API ou comando se estiverem prontos; senão, a ponte comigo.") }
        ActionButton { text: I18n.tr("Automático")
            primary: root.mode === "auto"
            onTapped: root.choose("auto") }
    }
}
