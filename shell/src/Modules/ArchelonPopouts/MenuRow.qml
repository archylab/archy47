// One row of a popout's list or menu: an icon (a symbol or a picture), the label, a quiet
// detail or key on the right, a check or radio mark, an arrow for a submenu.
//   check: 0 none, 1 checkbox, 2 radio;  checked: whether it's ticked
import QtQuick

Item {
    id: row
    property var ui: null
    property string icon: ""        // a Material Symbol
    property string image: ""       // or a picture (a tray app's own icon)
    property string text: ""
    property string detail: ""      // on the right, quiet (a key, a time)
    property bool mono: false       // the detail in the mono font
    property bool active: false     // accent: the current choice
    property bool danger: false
    property bool selected: false   // keyboard focus
    property bool arrow: false      // opens a submenu
    property int check: 0
    property bool checked: false
    property real progress: -1      // 0..1 fills the row (a confirmation that runs out)
    signal clicked()

    width: parent ? parent.width : 280
    height: 34
    opacity: enabled ? 1 : 0.4

    readonly property color tint: danger ? ui.danger : active ? ui.accent : ui.text

    Rectangle {
        anchors.fill: parent
        radius: row.ui.radius
        color: mouse.pressed ? Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.12)
             : mouse.containsMouse || row.selected ? Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.07) : "transparent"
    }
    Rectangle {
        visible: row.progress >= 0
        width: parent.width * Math.max(0, Math.min(1, row.progress))
        height: parent.height
        radius: row.ui.radius
        color: Qt.rgba(row.tint.r, row.tint.g, row.tint.b, 0.16)
    }
    Item {
        id: lead
        x: 8
        width: (row.icon || row.image || row.check) ? 20 : 0
        height: parent.height
        Text {
            anchors.centerIn: parent
            visible: !!row.icon && !row.check
            text: row.icon
            font.family: row.ui.iconFont
            font.pixelSize: 18
            color: row.danger || row.active ? row.tint : row.ui.muted
        }
        Image {
            anchors.centerIn: parent
            visible: !!row.image && !row.icon && !row.check
            source: row.image
            width: 16
            height: 16
            sourceSize: Qt.size(32, 32)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        Rectangle {
            anchors.centerIn: parent
            visible: row.check > 0
            width: 14
            height: 14
            radius: row.check === 2 ? 7 : row.ui.radius
            color: "transparent"
            border.width: 1
            border.color: row.checked ? row.ui.accent : row.ui.muted
            Rectangle {
                anchors.centerIn: parent
                visible: row.checked
                width: 8
                height: 8
                radius: row.check === 2 ? 4 : 1
                color: row.ui.accent
            }
        }
    }
    Text {
        anchors.left: lead.right
        anchors.leftMargin: lead.width > 0 ? 10 : 2
        anchors.right: side.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: row.text
        font.family: row.ui.font
        font.pixelSize: 13
        font.weight: row.active ? Font.DemiBold : Font.Normal
        color: row.danger || row.active ? row.tint : row.ui.text
        elide: Text.ElideRight
    }
    Row {
        id: side
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Text {
            visible: !!row.detail
            anchors.verticalCenter: parent.verticalCenter
            text: row.detail
            font.family: row.mono ? row.ui.mono : row.ui.font
            font.pixelSize: 12
            color: row.ui.muted
        }
        Text {
            visible: row.arrow
            anchors.verticalCenter: parent.verticalCenter
            text: "chevron_right"
            font.family: row.ui.iconFont
            font.pixelSize: 18
            color: row.ui.muted
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true

        cursorShape: Qt.PointingHandCursor
        onClicked: row.clicked()
    }
}
