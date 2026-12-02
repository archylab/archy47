// A small button: a label (or an icon), accent-filled when `primary`, red text when `danger`.
import QtQuick

Rectangle {
    id: pill
    property var ui: null
    property string label: ""
    property string icon: ""
    property bool primary: false
    property bool danger: false
    signal clicked()

    height: 30
    width: label ? pillText.implicitWidth + 24 : 30
    radius: ui.radius
    opacity: enabled ? 1 : 0.45
    color: primary ? (pillMouse.containsMouse ? Qt.lighter(ui.accent, 1.1) : ui.accent)
         : pillMouse.containsMouse ? Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.12)
         : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.06)
    Text {
        id: pillText
        anchors.centerIn: parent
        text: pill.label || pill.icon
        font.family: pill.label ? pill.ui.font : pill.ui.iconFont
        font.pixelSize: pill.label ? 12 : 18
        color: pill.primary ? (pill.ui.onAccent || "white") : pill.danger ? (pill.ui.danger || "#ef4444") : pill.ui.text
    }
    MouseArea {
        id: pillMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.clicked()
    }
}
