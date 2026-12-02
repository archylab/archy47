// One line of a live list (a network, a device): icon, name, detail, and buttons on the
// right. Click the line for its main action (`clicked`), a button for the rest.
//   buttons: [{ label, icon?, primary?, key }] -> pressed(key)
import QtQuick

Item {
    id: line

    property var ui: null
    property string icon: ""
    property string title: ""
    property string detail: ""
    property bool active: false        // connected / in use: shown in the accent colour
    property bool busy: false          // connecting: a moving dot
    property bool first: false
    property var buttons: []

    signal clicked()
    signal pressed(string key)

    width: parent ? parent.width : 400
    height: 56

    Rectangle {
        visible: !line.first
        x: 16
        width: parent.width - 32
        height: 1
        color: Qt.rgba(line.ui.text.r, line.ui.text.g, line.ui.text.b, 0.07)
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: line.ui.radius
        visible: mouse.containsMouse
        color: Qt.rgba(line.ui.text.r, line.ui.text.g, line.ui.text.b, 0.03)
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: line.clicked()
    }
    Text {
        id: glyph
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        text: line.icon
        font.family: line.ui.iconFont
        font.pixelSize: 22
        color: line.active ? line.ui.accent : line.ui.muted
        SequentialAnimation on opacity {
            running: line.busy
            loops: Animation.Infinite
            NumberAnimation { to: 0.3; duration: 500 }
            NumberAnimation { to: 1; duration: 500 }
            onStopped: glyph.opacity = 1
        }
    }
    Column {
        anchors.left: glyph.right
        anchors.leftMargin: 14
        anchors.right: buttonRow.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
            width: parent.width
            text: line.title
            font.family: line.ui.font
            font.pixelSize: 14
            font.weight: line.active ? Font.DemiBold : Font.Normal
            color: line.ui.text
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: !!line.detail
            text: line.detail
            font.family: line.ui.font
            font.pixelSize: 12
            color: line.active ? line.ui.accent : line.ui.muted
            elide: Text.ElideRight
        }
    }
    Row {
        id: buttonRow
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Repeater {
            model: line.buttons
            Rectangle {
                id: b
                required property var modelData
                height: 30
                width: b.modelData.label ? bText.implicitWidth + 24 : 30
                radius: line.ui.radius
                color: b.modelData.primary ? (bMouse.containsMouse ? Qt.lighter(line.ui.accent, 1.1) : line.ui.accent)
                     : bMouse.containsMouse ? Qt.rgba(line.ui.text.r, line.ui.text.g, line.ui.text.b, 0.12)
                     : Qt.rgba(line.ui.text.r, line.ui.text.g, line.ui.text.b, 0.06)
                Text {
                    id: bText
                    anchors.centerIn: parent
                    text: b.modelData.label || b.modelData.icon
                    font.family: b.modelData.label ? line.ui.font : line.ui.iconFont
                    font.pixelSize: b.modelData.label ? 12 : 18
                    color: b.modelData.primary ? "white" : line.ui.text
                }
                MouseArea {
                    id: bMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: line.pressed(b.modelData.key)
                }
            }
        }
    }
}
