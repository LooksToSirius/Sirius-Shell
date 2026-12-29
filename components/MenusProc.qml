import QtQuick
import Quickshell
import Quickshell.Io
Process {
    property string kind: ""
    signal done(string kind, string text)
    stdout: StdioCollector { onStreamFinished: done(kind, text) }
}
