// The tray face: the apps' own icons in a row, then a chevron when some are hidden (it shows
// them too, quiet, until clicked again). Plain QtQuick; Widgets/Tray.qml feeds it.
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: face

    property var ui
    property var items: []          // [{source, hidden}]
    property bool showHidden: false
    property int openIndex: -1      // the item whose menu is open

    signal clicked(int index, int button, Item anchor)
    signal toggleHidden

    readonly property bool anyHidden: items.some(it => it.hidden)
    readonly property int size: ui.m.icon

    implicitWidth: row.implicitWidth
    implicitHeight: ui.m.height

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter

        Repeater {
            model: face.items

            Item {
                id: slot
                required property var modelData
                required property int index
                visible: !modelData.hidden || face.showHidden
                width: face.ui.m.slot
                height: face.ui.m.height

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: face.ui.m.inset + 2
                    anchors.bottomMargin: face.ui.m.inset + 2
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    radius: height / 2
                    color: face.openIndex === slot.index ? Qt.rgba(face.ui.accent.r, face.ui.accent.g, face.ui.accent.b, 0.16)
                         : area.containsMouse ? Qt.rgba(face.ui.text.r, face.ui.text.g, face.ui.text.b, 0.06) : "transparent"
                }

                Image {
                    anchors.centerIn: parent
                    width: face.size
                    height: face.size
                    sourceSize: Qt.size(face.size * 2, face.size * 2)
                    source: slot.modelData.source || ""
                    smooth: true
                    asynchronous: true
                    opacity: slot.modelData.hidden ? 0.55 : 1
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => face.clicked(slot.index, event.button, slot)
                }
            }
        }

        BarCell {
            visible: face.anyHidden
            ui: face.ui
            icon: face.showHidden ? "chevron_left" : "chevron_right"
            quiet: true
            onClicked: face.toggleHidden()
        }
    }
}
