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
                width: face.labelled ? Math.max(face.ui.m.slot, chip.width + 6) : 22
                height: face.ui.m.height

                // With labels: a round chip per workspace; the current one filled with the
                // accent, the rest only on hover. Without: a dash, below.
                Rectangle {
                    id: chip
                    anchors.centerIn: parent
                    height: face.labelled ? face.ui.m.pill - 4 : parent.height - 6
                    width: face.labelled ? Math.max(height, label.implicitWidth + 14) : 22
                    radius: height / 2
                    color: mark.modelData.active && face.labelled ? face.ui.accent
                         : hover.containsMouse ? Qt.rgba(face.ui.text.r, face.ui.text.g, face.ui.text.b, 0.08) : "transparent"
                    Behavior on color { ColorAnimation { duration: 140 } }
                }

                Text {
                    id: label
                    visible: face.labelled
                    anchors.centerIn: parent
                    text: mark.modelData.label
                    font.family: face.ui.font
                    font.features: { "tnum": 1 }
                    font.pixelSize: face.ui.m.text
                    font.weight: mark.modelData.active ? Font.Bold : Font.Medium
                    color: mark.modelData.active ? face.ui.surface : face.inkFor(mark.modelData)
                    opacity: mark.modelData.active || mark.modelData.occupied || mark.modelData.urgent ? 1 : 0.5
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
