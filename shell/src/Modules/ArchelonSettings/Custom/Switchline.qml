// A line with a switch: the "Wi-Fi", "Bluetooth" master switches at the top of a list.
import QtQuick

Item {
    id: sw
    property var ui: null
    property string label: ""
    property string detail: ""
    property bool checked: false
    property bool first: true
    signal toggled(bool on)

    width: parent ? parent.width : 400
    height: detail ? 62 : 52

    Rectangle {
        visible: !sw.first
        x: 16; width: parent.width - 32; height: 1
        color: Qt.rgba(sw.ui.text.r, sw.ui.text.g, sw.ui.text.b, 0.07)
    }
    Column {
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 100
        spacing: 3
        Text { text: sw.label; font.family: sw.ui.font; font.pixelSize: 14; font.weight: Font.DemiBold; color: sw.ui.text }
        Text { visible: !!sw.detail; text: sw.detail; font.family: sw.ui.font; font.pixelSize: 12; color: sw.ui.muted; width: parent.width; elide: Text.ElideRight }
    }
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        width: 44; height: 24; radius: 12
        color: sw.checked ? sw.ui.accent : Qt.rgba(sw.ui.text.r, sw.ui.text.g, sw.ui.text.b, 0.16)
        Rectangle {
            width: 18; height: 18; radius: 9; y: 3
            x: sw.checked ? 23 : 3
            color: sw.checked ? "white" : Qt.rgba(sw.ui.text.r, sw.ui.text.g, sw.ui.text.b, 0.75)
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sw.toggled(!sw.checked) }
}
