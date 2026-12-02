// A choice with more options than fit beside its label: the label, then the options as
// chips that wrap. options [[value, "Label"], ...]; `chosen(value)`. A 1 px line above
// unless `first`, like Option.
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: ch
    property var ui: null
    property string label: ""
    property var options: []
    property var value
    property bool first: false
    property int indent: 18
    signal chosen(var value)

    width: parent ? parent.width : 400
    height: col.implicitHeight + 24

    Rectangle {
        visible: !ch.first
        x: 16; width: parent.width - 32; height: 1
        color: Qt.rgba(ch.ui.text.r, ch.ui.text.g, ch.ui.text.b, 0.07)
    }
    Column {
        id: col
        x: ch.indent
        y: 12
        width: ch.width - ch.indent - 18
        spacing: 8
        Text {
            visible: !!ch.label
            width: parent.width
            text: ch.label
            font.family: ch.ui.font
            font.pixelSize: 14
            color: ch.ui.text
            elide: Text.ElideRight
        }
        Flow {
            width: parent.width
            spacing: 4
            Repeater {
                model: ch.options
                Rectangle {
                    id: c
                    required property var modelData
                    readonly property bool on: String(modelData[0]) === String(ch.value)
                    height: 28
                    width: cText.implicitWidth + 22
                    radius: ch.ui.radius
                    color: on ? Qt.rgba(ch.ui.accent.r, ch.ui.accent.g, ch.ui.accent.b, 0.22)
                         : cMouse.containsMouse ? Qt.rgba(ch.ui.text.r, ch.ui.text.g, ch.ui.text.b, 0.10)
                         : Qt.rgba(ch.ui.text.r, ch.ui.text.g, ch.ui.text.b, 0.05)
                    Text {
                        id: cText
                        anchors.centerIn: parent
                        text: c.modelData[1]
                        font.family: ch.ui.font
                        font.pixelSize: 12
                        color: c.on ? ch.ui.accent : ch.ui.text
                    }
                    MouseArea {
                        id: cMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ch.chosen(c.modelData[0])
                    }
                }
            }
        }
    }
}
