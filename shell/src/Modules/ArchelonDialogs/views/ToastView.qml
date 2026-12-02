// A toast: one short line (an icon by its kind), maybe details to open, and an x.
//   level: 0 info, 1 warning, 2 error
import QtQuick

Rectangle {
    id: toast
    property var ui: null
    property string message: ""
    property string details: ""
    property string command: ""
    property int level: 0
    property bool closable: false
    property bool expanded: false
    property int maxWidth: 560
    signal dismissed()
    signal toggled()
    signal copyDetails()

    readonly property color tone: level === 2 ? ui.danger : ui.accent
    width: expanded && details ? maxWidth : Math.min(maxWidth, Math.max(220, line.implicitWidth + 32))
    height: col.implicitHeight + 20
    radius: ui.radius
    color: ui.surface
    border.width: 1
    border.color: Qt.rgba(tone.r, tone.g, tone.b, level === 0 ? 0.6 : 0.85)

    Column {
        id: col
        x: 14
        y: 10
        width: toast.width - 28
        spacing: 8
        Row {
            id: line
            spacing: 10
            Text {
                id: glyph
                anchors.verticalCenter: parent.verticalCenter
                text: toast.level === 2 ? "error" : toast.level === 1 ? "warning" : "info"
                font.family: toast.ui.iconFont
                font.pixelSize: 18
                color: toast.tone
            }
            Text {
                id: msg
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, toast.maxWidth - 28 - glyph.width - buttons.width - 20)
                text: toast.message
                font.family: toast.ui.font
                font.pixelSize: 13
                color: toast.ui.text
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            Row {
                id: buttons
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Repeater {
                    model: (toast.details ? [toast.expanded ? "expand_less" : "expand_more"] : []).concat(toast.closable || toast.details ? ["close"] : [])
                    Text {
                        required property string modelData
                        text: modelData
                        font.family: toast.ui.iconFont
                        font.pixelSize: 18
                        color: toast.ui.muted
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: parent.modelData === "close" ? toast.dismissed() : toast.toggled()
                        }
                    }
                }
            }
        }
        Rectangle {
            visible: toast.expanded && toast.details !== ""
            width: parent.width
            height: visible ? detailText.implicitHeight + 16 : 0
            radius: toast.ui.radius
            color: Qt.rgba(toast.ui.text.r, toast.ui.text.g, toast.ui.text.b, 0.05)
            TextEdit {
                id: detailText
                x: 8; y: 8
                width: parent.width - 16 - 24
                text: toast.details + (toast.command ? "\n\n" + toast.command : "")
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                font.family: toast.ui.mono
                font.pixelSize: 11
                color: toast.ui.text
            }
            Text {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                text: "content_copy"
                font.family: toast.ui.iconFont
                font.pixelSize: 16
                color: toast.ui.muted
                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: toast.copyDetails() }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: if (toast.details) toast.toggled()
    }
}
