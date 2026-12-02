// A small square icon button (header actions, back, media controls).
import QtQuick

Rectangle {
    id: b
    property var ui: null
    property string icon: ""
    property int size: 32
    property int glyph: 18
    property color tint: ui.text
    property bool filled: false        // the accent fill (play while playing)
    property string tip: ""
    signal clicked()

    width: size
    height: size
    radius: ui.radius
    color: filled ? ui.accent
         : mouse.pressed ? Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.14)
         : mouse.containsMouse ? Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.08) : "transparent"
    Behavior on color { ColorAnimation { duration: 90 } }

    Accessible.role: Accessible.Button
    Accessible.name: tip || icon

    Text {
        anchors.centerIn: parent
        text: b.icon
        font.family: b.ui.iconFont
        font.pixelSize: b.glyph
        color: b.filled ? b.ui.onAccent : b.tint
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
