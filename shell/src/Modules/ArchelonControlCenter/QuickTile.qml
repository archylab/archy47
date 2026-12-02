// One quick toggle: icon, name, state. Flat; the accent fill when on. Click it to switch;
// the arrow on the right (when it has one) opens its list in place.
//   tile: { id, icon, title, sub, on, busy, detail }
import QtQuick

Item {
    id: t
    property var ui: null
    property var tile: ({})
    signal toggled()
    signal opened()

    readonly property bool on: !!tile.on
    readonly property bool hasDetail: !!tile.detail
    // The fill when on: ui.tileOn / ui.tileOnText (the control centre's tile colour
    // setting), else the accent.
    readonly property color fill: ui.tileOn ?? ui.accent
    readonly property color fillText: ui.tileOnText ?? ui.onAccent
    readonly property color fg: on ? fillText : ui.text
    readonly property color quiet: on ? Qt.rgba(fillText.r, fillText.g, fillText.b, 0.78) : ui.muted

    height: 52
    Accessible.role: Accessible.CheckBox
    Accessible.name: tile.title || ""
    Accessible.checked: on

    Rectangle {
        anchors.fill: parent
        radius: t.ui.radius
        color: t.on ? (main.containsMouse ? Qt.lighter(t.fill, 1.08) : t.fill)
                    : Qt.rgba(t.ui.text.r, t.ui.text.g, t.ui.text.b, main.containsMouse ? 0.10 : 0.06)
        Behavior on color { ColorAnimation { duration: 140 } }
    }
    MouseArea {
        id: main
        anchors.fill: parent
        anchors.rightMargin: t.hasDetail ? arrow.width : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: t.toggled()
    }
    Text {
        id: glyph
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        text: t.tile.icon || ""
        font.family: t.ui.iconFont
        font.pixelSize: 20
        color: t.fg
        SequentialAnimation on opacity {
            running: !!t.tile.busy
            loops: Animation.Infinite
            NumberAnimation { to: 0.35; duration: 500 }
            NumberAnimation { to: 1; duration: 500 }
            onStopped: glyph.opacity = 1
        }
    }
    Column {
        anchors.left: glyph.right
        anchors.leftMargin: 10
        anchors.right: t.hasDetail ? arrow.left : parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Text {
            width: parent.width
            text: t.tile.title || ""
            font.family: t.ui.font
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: t.fg
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: !!t.tile.sub
            text: t.tile.sub || ""
            font.family: t.ui.font
            font.pixelSize: 12
            color: t.quiet
            elide: Text.ElideRight
        }
    }
    Item {
        id: arrow
        visible: t.hasDetail
        anchors.right: parent.right
        width: 30
        height: parent.height
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: parent.height - 20
            color: t.on ? Qt.rgba(t.fillText.r, t.fillText.g, t.fillText.b, 0.3)
                        : Qt.rgba(t.ui.text.r, t.ui.text.g, t.ui.text.b, 0.12)
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            anchors.leftMargin: 4
            radius: t.ui.radius
            visible: side.containsMouse
            color: t.on ? Qt.rgba(t.fillText.r, t.fillText.g, t.fillText.b, 0.14)
                        : Qt.rgba(t.ui.text.r, t.ui.text.g, t.ui.text.b, 0.08)
        }
        Text {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            text: "chevron_right"
            font.family: t.ui.iconFont
            font.pixelSize: 18
            color: t.fg
        }
        MouseArea {
            id: side
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: t.opened()
        }
    }
}
