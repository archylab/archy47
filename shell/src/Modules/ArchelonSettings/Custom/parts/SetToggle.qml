// A settings line with a switch on the right, like a schema toggle row, for custom
// components: label (and a hint), `checked`, `toggled(on)`.
import QtQuick

Item {
    id: row

    property var ui: null
    property string label: ""
    property string hint: ""
    property bool checked: false
    property bool first: false
    property real indent: 0

    signal toggled(bool on)

    width: parent ? parent.width : 400
    height: hint ? 62 : 52
    opacity: enabled ? 1 : 0.45

    Rectangle {
        visible: !row.first
        x: 16
        width: parent.width - 32
        height: 1
        color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.07)
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: row.ui.radius
        visible: mouse.containsMouse && row.enabled
        color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.03)
    }
    Column {
        x: 18 + row.indent
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - 80
        spacing: 3
        Text {
            width: parent.width
            text: row.label
            font.family: row.ui.font
            font.pixelSize: 14
            color: row.ui.text
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: !!row.hint
            text: row.hint
            font.family: row.ui.font
            font.pixelSize: 12
            color: row.ui.muted
            elide: Text.ElideRight
        }
    }
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        width: 44
        height: 24
        radius: 12
        color: row.checked ? row.ui.accent : Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.16)
        Rectangle {
            width: 18
            height: 18
            radius: 9
            y: 3
            x: row.checked ? 23 : 3
            color: row.checked ? "white" : Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.75)
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: row.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: row.toggled(!row.checked)
    }
}
