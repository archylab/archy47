// Archelon: a thin rounded meter (battery, plan limits, the day so far). A faint track and
// an accent fill that eases to new values.
import QtQuick
import qs.Common

Rectangle {
    id: meter

    property real value: 0          // 0..1
    property color fillColor: Theme.primary

    implicitHeight: 4
    radius: height / 2
    color: Theme.withAlpha(Theme.surfaceText, 0.09)

    Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        radius: parent.radius
        width: meter.value <= 0 ? 0 : Math.max(height, parent.width * Math.min(1, meter.value))
        color: meter.fillColor
        Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 200 } }
    }
}
