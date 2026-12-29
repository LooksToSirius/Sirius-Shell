import Quickshell
import Quickshell.Wayland
import QtQuick
import "../config"
// Camada transparente de clique-fora: cobre a tela abaixo da barra
// (margins.top preserva as capsulas, que continuam trocando de painel)
// e abaixo dos paineis (que sobem pra WlrLayer.Overlay). Clicar nela
// fecha o painel; o clique nao vaza pro app embaixo.
// Namespace sem "sirius:" de proposito: fora da regra de blur do Hyprland.
PanelWindow {
    id: root
    property bool active: false
    signal clicked()
    visible: active
    anchors.top: true; anchors.left: true; anchors.right: true; anchors.bottom: true
    margins.top: Config.barMargin + Config.barThickness
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "sirius-outside-catcher"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    MouseArea { anchors.fill: parent; onClicked: root.clicked() }
}
