// The workspaces face: the Home button, then one mark per workspace. With labels (numbers or
// names) each is its label; without, a short dash, long and accent for the current one.
// Plain QtQuick; Widgets/Workspaces.qml feeds it from Hyprland.
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: face

    property var ui
    property bool home: true            // show the Home button
    property bool homeActive: false     // on the desktop workspace
    property var items: []              // [{label, active, occupied, urgent}]

    signal homeClicked
    signal clicked(int index)
    signal secondary                    // right click: the overview
    signal wheel(var event)

    readonly property bool labelled: items.some(it => it.label !== "")

    implicitWidth: row.implicitWidth + ui.m.pad
    implicitHeight: ui.m.height

    function inkFor(it) {
        if (it.active)
            return ui.accent;
        if (it.urgent)
            return ui.warn;
        return it.occupied ? ui.text : ui.quiet;
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: face.secondary()
        onWheel: event => face.wheel(event)
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        x: face.ui.m.pad / 2
        spacing: 0

        BarCell {
            visible: face.home
            ui: face.ui
            icon: "home"
            active: face.homeActive
            quiet: !face.homeActive
            onClicked: button => button === Qt.LeftButton ? face.homeClicked() : face.secondary()
        }

        Repeater {
            model: face.items

            Item {
                id: mark
                required property var modelData
                required property int index
                width: face.labelled ? Math.max(face.ui.m.height - 6, label.implicitWidth + 14) : 22
                height: face.ui.m.height

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 3
                    anchors.bottomMargin: 3
                    radius: face.ui.radius
                    color: mark.modelData.active && face.labelled ? Qt.rgba(face.ui.accent.r, face.ui.accent.g, face.ui.accent.b, 0.16)
                         : hover.containsMouse ? Qt.rgba(face.ui.text.r, face.ui.text.g, face.ui.text.b, 0.06) : "transparent"
                }

                Text {
                    id: label
                    visible: face.labelled
                    anchors.centerIn: parent
                    text: mark.modelData.label
                    font.family: face.ui.mono
                    font.pixelSize: face.ui.m.text
                    font.weight: mark.modelData.active ? Font.DemiBold : Font.Normal
                    color: face.inkFor(mark.modelData)
                }

                Rectangle {
                    visible: !face.labelled
                    anchors.centerIn: parent
                    width: mark.modelData.active ? 16 : 8
                    height: 3
                    radius: Math.min(1.5, face.ui.radius)
                    color: face.inkFor(mark.modelData)
                    Behavior on width { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: hover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => event.button === Qt.LeftButton ? face.clicked(mark.index) : face.secondary()
                    onWheel: event => face.wheel(event)
                }
            }
        }
    }
}
