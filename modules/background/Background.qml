import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../services"
import "../../theme"
PanelWindow {
    id: root
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "sirius:background"
    color: Theme.background
    property string shown: ""
    property bool flip: false
    Image { id: imgA; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; opacity: root.flip ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.wallpaper; easing.type: Motion.easeInOut } } }
    Image { id: imgB; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; opacity: root.flip ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.wallpaper; easing.type: Motion.easeInOut } } }
    Connections {
        target: Wallpaper
        function onCurrentChanged() {
            const p = Wallpaper.current
            if (!p || p === root.shown) return
            root.shown = p
            if (root.flip) imgA.source = "file://" + p; else imgB.source = "file://" + p
            root.flip = !root.flip
        }
    }
}
