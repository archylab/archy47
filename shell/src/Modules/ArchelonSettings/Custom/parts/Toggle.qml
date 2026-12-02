// A small on/off switch.
import QtQuick

Rectangle {
    id: sw
    property var ui: null
    property bool checked: false
    signal toggled(bool on)

    width: 40; height: 22; radius: 11
    color: checked ? ui.accent : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.16)
    Rectangle {
        width: 16; height: 16; radius: 8; y: 3
        x: sw.checked ? 21 : 3
        color: sw.checked ? "white" : Qt.rgba(sw.ui.text.r, sw.ui.text.g, sw.ui.text.b, 0.75)
        Behavior on x { NumberAnimation { duration: 120 } }
    }
    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: sw.toggled(!sw.checked) }
}
