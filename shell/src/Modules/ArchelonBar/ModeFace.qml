// The desktop mode's face: a little drawing of windows, tiled side by side (Keyboard) or
// stacked in a cascade (Classic), that slides from one to the other when the mode
// changes. Plain QtQuick; Widgets/DesktopMode.qml feeds it, tests/bar-preview draws it.
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: face

    property var ui
    property bool floating: false      // the workspace in front floats (Classic)
    property bool hovered: false
    property bool pressed: false
    property bool reduceMotion: false

    implicitWidth: ui.m.slot
    implicitHeight: ui.m.height

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: face.ui.m.inset + 2
        anchors.bottomMargin: face.ui.m.inset + 2
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        radius: height / 2
        color: face.pressed ? Qt.rgba(face.ui.accent.r, face.ui.accent.g, face.ui.accent.b, 0.16)
             : face.hovered ? Qt.rgba(face.ui.text.r, face.ui.text.g, face.ui.text.b, 0.06) : "transparent"
    }

    // Three windows in a box the size of an icon. Tiled: one tall on the left, two on
    // the right. Cascade: three the same size, each a step down and to the right.
    Item {
        id: box
        anchors.centerIn: parent
        width: Math.round(face.ui.m.icon * 0.94)
        height: width
        readonly property real u: width / 16
        readonly property real line: Math.max(1.4, u * 1.5)
        readonly property var tiled: [[0, 0, 7.2, 16], [8.8, 0, 7.2, 7.2], [8.8, 8.8, 7.2, 7.2]]
        readonly property var cascade: [[0, 0, 10.5, 8.5], [2.75, 3.75, 10.5, 8.5], [5.5, 7.5, 10.5, 8.5]]

        Repeater {
            model: 3
            Rectangle {
                id: win
                required property int index
                readonly property var r: (face.floating ? box.cascade : box.tiled)[index]
                x: r[0] * box.u
                y: r[1] * box.u
                width: r[2] * box.u
                height: r[3] * box.u
                z: index
                radius: box.u * 1.6
                // Stacked windows hide the ones behind; tiled ones are filled tiles.
                color: face.floating ? Qt.rgba(face.ui.surface.r, face.ui.surface.g, face.ui.surface.b, 1) : "transparent"
                border.width: box.line
                border.color: face.ui.text
                // The front window's titlebar, in the cascade.
                Rectangle {
                    visible: face.floating && win.index === 2
                    x: win.border.width
                    y: win.border.width
                    width: win.width - win.border.width * 2
                    height: box.u * 2
                    color: face.ui.text
                    opacity: 0.85
                }
                Behavior on x { enabled: !face.reduceMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: !face.reduceMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: !face.reduceMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: !face.reduceMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            }
        }
    }
}
