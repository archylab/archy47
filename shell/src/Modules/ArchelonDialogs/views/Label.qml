// Text in a dialog: the dialog font, muted or not, wrapping by default.
import QtQuick

Text {
    property var ui: null
    property bool muted: false
    property bool mono: false
    property int size: 13
    width: parent ? parent.width : implicitWidth
    font.family: mono ? ui.mono : ui.font
    font.pixelSize: size
    color: muted ? ui.muted : ui.text
    wrapMode: Text.Wrap
    textFormat: Text.PlainText
}
