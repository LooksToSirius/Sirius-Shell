.pragma library
// Roteamento puro de monitores: quem hospeda servicos, onde a
// superficie abre. Servico (notificacoes, captura, processos da
// barra, IPC, atalhos globais) vive UMA vez, no monitor primario.
// Barra e fundo existem por monitor; painel abre no monitor ativo.
function primaryName(names) {
    return names && names.length > 0 ? names[0] : ""
}
function isHost(names, name) {
    return name !== "" && name === primaryName(names)
}
// Monitor ativo valido ou primario: monitor que sumiu (cabo
// arrancado) nunca deixa superficie orfa sem tela.
function activeName(names, requested) {
    if (requested && names && names.indexOf(requested) >= 0)
        return requested
    return primaryName(names)
}
function shouldOpenOn(names, requested, screenName) {
    return screenName === activeName(names, requested)
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = { primaryName: primaryName, isHost: isHost,
        activeName: activeName, shouldOpenOn: shouldOpenOn }
}
