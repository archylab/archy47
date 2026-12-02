// A few choices side by side: options [[value, "Label"], ...]; `chosen(value)`.
import QtQuick

Row {
    id: seg
    property var ui: null
    property var options: []
    property var value
    signal chosen(var value)
    spacing: 4
    Repeater {
        model: seg.options
        Rectangle {
            id: s
            required property var modelData
            readonly property bool on: String(modelData[0]) === String(seg.value)
            height: 28
            width: sText.implicitWidth + 22
            radius: seg.ui.radius
            color: on ? Qt.rgba(seg.ui.accent.r, seg.ui.accent.g, seg.ui.accent.b, 0.22)
                 : sMouse.containsMouse ? Qt.rgba(seg.ui.text.r, seg.ui.text.g, seg.ui.text.b, 0.10)
                 : Qt.rgba(seg.ui.text.r, seg.ui.text.g, seg.ui.text.b, 0.05)
            Text {
                id: sText
                anchors.centerIn: parent
                text: s.modelData[1]
                font.family: seg.ui.font
                font.pixelSize: 12
                color: s.on ? seg.ui.accent : seg.ui.text
            }
            MouseArea { id: sMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: seg.chosen(s.modelData[0]) }
        }
    }
}
