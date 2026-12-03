// A small text button: quiet by default, accent-filled when `primary`.
import QtQuick

Rectangle {
    id: b
    property var ui: null
    property string text: ""
    property string icon: ""
    property bool primary: false
    signal clicked()

    implicitHeight: 30
    implicitWidth: label.implicitWidth + (icon ? 22 : 0) + 24
    radius: height / 2
    color: primary ? (mouse.containsMouse ? Qt.lighter(ui.accent, 1.08) : ui.accent)
         : mouse.containsMouse ? Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.12) : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.06)
    Accessible.role: Accessible.Button
    Accessible.name: text

    Row {
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: !!b.icon
            anchors.verticalCenter: parent.verticalCenter
            text: b.icon
            font.family: b.ui.iconFont
            font.pixelSize: 16
            color: b.primary ? b.ui.onAccent : b.ui.text
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: b.text
            font.family: b.ui.font
            font.pixelSize: 12
            color: b.primary ? b.ui.onAccent : b.ui.text
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
