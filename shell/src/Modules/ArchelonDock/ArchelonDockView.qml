// Archelon Dock's face: the panel of app icons, the name over the one pointed at, and the
// right-click menu. It only draws what it's handed (ArchelonDock.qml fills it in the
// shell, tests/dock-preview with made-up apps), so it needs nothing from the shell.
import QtQuick
import "dock.js" as Dock

Item {
    id: view

    property var ui                       // colours and fonts, as the bar's
    property var items: []                // [{ id, name, icon, pinned, count, minimized, focused, first }]
    property real hidden: 0               // 0: up; 1: slid below the screen's edge
    property int hoverIndex: -1
    property int menuIndex: -1            // the app whose menu is open
    property var menuRows: []             // [{ action, label }]
    property int menuHover: -1

    signal activated(int index, int button)
    signal menuChosen(int index, string action)

    readonly property var m: Dock.metrics()
    readonly property bool divider: items.some(i => i.first)
    readonly property real panelWidth: Dock.panelWidth(m, items.length, divider)
    readonly property real panelHeight: Dock.panelHeight(m)
    readonly property alias panel: panel
    readonly property alias menu: menu

    implicitWidth: Math.max(panelWidth, m.menuWidth) + 2 * m.margin
    implicitHeight: Dock.headroom(m) + panelHeight + m.margin

    function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }
    // Where something `w` wide sits to be centred over cell `index`, kept inside the view.
    function over(index, w) {
        const cell = cells.itemAt(index);
        if (!cell)
            return 0;
        const centre = panel.x + row.x + cell.x + cell.width - m.cell / 2;
        return Math.max(m.margin, Math.min(width - m.margin - w, centre - w / 2));
    }

    Rectangle {
        id: panel
        width: view.panelWidth
        height: view.panelHeight
        x: Math.round((view.width - width) / 2)
        y: view.height - view.m.margin - height + view.hidden * (height + view.m.margin)
        color: view.tint(view.ui.surface, 0.9)
        radius: view.ui.radius
        border.width: 1
        border.color: view.tint(view.ui.text, 0.08)

        Row {
            id: row
            x: view.m.pad
            y: view.m.pad
            spacing: view.m.gap

            Repeater {
                id: cells
                model: view.items

                Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool pointed: view.hoverIndex === index
                    readonly property real lead: !!modelData.first ? 2 * view.m.pad + 1 - view.m.gap : 0
                    width: lead + view.m.cell
                    height: view.m.cell

                    // Between the pins and the other open apps.
                    Rectangle {
                        visible: !!cell.modelData.first
                        x: view.m.pad - view.m.gap
                        y: 14
                        width: 1
                        height: parent.height - 28
                        color: view.tint(view.ui.text, 0.12)
                    }

                    Rectangle {
                        id: back
                        x: cell.lead
                        width: view.m.cell
                        height: view.m.cell
                        color: "transparent"

                        Image {
                            id: icon
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: Math.round((parent.height - view.m.mark - height) / 2) - 1
                               - (cell.pointed || view.menuIndex === cell.index ? 2 : 0)
                            scale: area.pressed ? 0.92 : cell.pointed || view.menuIndex === cell.index ? 1.06 : 1
                            Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            width: view.m.icon
                            height: view.m.icon
                            sourceSize.width: view.m.icon * 2
                            sourceSize.height: view.m.icon * 2
                            source: cell.modelData.icon || ""
                            asynchronous: true
                            smooth: true
                            visible: status === Image.Ready
                        }
                        // No icon to be found: the app's initial.
                        Rectangle {
                            x: icon.x
                            y: icon.y
                            width: icon.width
                            height: icon.height
                            scale: icon.scale
                            visible: !icon.visible
                            radius: view.ui.radius
                            color: view.tint(view.ui.text, 0.1)
                            Text {
                                anchors.centerIn: parent
                                text: (cell.modelData.name || "?").charAt(0).toUpperCase()
                                color: view.ui.text
                                font.family: view.ui.font
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                            }
                        }

                        // Open: a small dot; the app in front, in the accent; every window
                        // minimised: a ring.
                        Rectangle {
                            readonly property bool allMinimized: cell.modelData.count > 0 && cell.modelData.minimized === cell.modelData.count
                            visible: cell.modelData.count > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: parent.height - view.m.mark - 1
                            width: view.m.mark
                            height: view.m.mark
                            radius: width / 2
                            color: allMinimized ? "transparent" : cell.modelData.focused ? view.ui.accent : view.tint(view.ui.text, 0.45)
                            border.width: allMinimized ? 1 : 0
                            border.color: view.tint(view.ui.text, 0.6)
                        }

                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onContainsMouseChanged: {
                                if (containsMouse)
                                    view.hoverIndex = cell.index;
                                else if (view.hoverIndex === cell.index)
                                    view.hoverIndex = -1;
                            }
                            onClicked: mouse => view.activated(cell.index, mouse.button)
                        }
                    }
                }
            }
        }
    }

    // The name of the app pointed at.
    Rectangle {
        id: label
        readonly property var item: view.items[view.hoverIndex]
        visible: !!item && view.menuIndex < 0 && view.hidden < 0.5
        width: Math.min(view.width - 2 * view.m.margin, name.implicitWidth + 2 * 10)
        height: 24
        x: Math.round(view.over(view.hoverIndex, width))
        y: panel.y - view.m.lift - height
        color: view.tint(view.ui.surface, 0.94)
        radius: view.ui.radius
        Text {
            id: name
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 20)
            elide: Text.ElideRight
            text: label.item ? label.item.name : ""
            color: view.ui.text
            font.family: view.ui.font
            font.pixelSize: view.m.text
        }
    }

    Rectangle {
        id: menu
        visible: view.menuIndex >= 0 && view.menuIndex < view.items.length && view.menuRows.length > 0
        width: view.m.menuWidth
        height: view.menuRows.length * view.m.row + 2 * view.m.pad
        x: Math.round(view.over(view.menuIndex, width))
        y: panel.y - view.m.lift - height
        color: view.tint(view.ui.surface, 0.98)
        radius: view.ui.radius
        border.width: 1
        border.color: view.tint(view.ui.text, 0.08)

        Column {
            x: view.m.pad
            y: view.m.pad
            width: parent.width - 2 * view.m.pad
            Repeater {
                model: view.menuRows
                Rectangle {
                    id: line
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: view.m.row
                    radius: view.ui.radius
                    color: lineArea.pressed ? view.tint(view.ui.accent, 0.16)
                         : view.menuHover === index ? view.tint(view.ui.text, 0.06) : "transparent"
                    Text {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 20
                        elide: Text.ElideRight
                        text: line.modelData.label
                        color: line.modelData.action === "close" ? view.ui.danger : view.ui.text
                        font.family: view.ui.font
                        font.pixelSize: view.m.text
                    }
                    MouseArea {
                        id: lineArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onContainsMouseChanged: {
                            if (containsMouse)
                                view.menuHover = line.index;
                            else if (view.menuHover === line.index)
                                view.menuHover = -1;
                        }
                        onClicked: view.menuChosen(view.menuIndex, line.modelData.action)
                    }
                }
            }
        }
    }
}
