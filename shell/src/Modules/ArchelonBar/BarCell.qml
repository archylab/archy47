// One widget's face on the bar, with the hover and pressed looks. A widget with icons shows
// only its icons, each in a slot of the same width (so a row of them is evenly spaced); a
// widget without one (the clock, the window title) shows its words. Plain QtQuick (colours, fonts and sizes come in through `ui`), so the
// preview can draw it without a session. Most widgets are just this with live values.
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: cell

    // {text, quiet, accent, warn, danger, font, mono, icons, radius, m: bar.js metrics}
    property var ui
    property string icon: ""
    property var icons: []          // several: names, or {name, color}
    property string text: ""
    property string note: ""        // quiet words before the text ("Mon 30 Nov" before the time)
    property string after: ""       // and after it
    property string reserve: ""     // the widest text it will show, so figures don't make it jump
    property bool mono: false       // figures (clock, percentages)
    property bool quiet: false      // muted, for things that are just there
    property bool active: false     // accent: the thing it stands for is on
    property color tint: "transparent"   // a colour for the icon (a warning), when set
    property bool open: false       // its popout is open
    property bool dot: false        // a small accent dot on the first icon (unread)
    property bool hoverable: true
    property real maxTextWidth: -1  // elide the label past this (-1: no limit)
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed

    signal clicked(int button)
    signal wheel(var event)

    readonly property color ink: active ? ui.accent : quiet ? ui.quiet : ui.text
    readonly property var iconList: (icon ? [icon] : []).concat(icons || [])
    readonly property bool iconOnly: iconList.length > 0

    implicitWidth: iconOnly ? iconList.length * ui.m.slot : content.implicitWidth + ui.m.pad * 2
    implicitHeight: ui.m.height

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: cell.ui.m.inset + 2
        anchors.bottomMargin: cell.ui.m.inset + 2
        anchors.leftMargin: cell.iconOnly ? 2 : 0
        anchors.rightMargin: cell.iconOnly ? 2 : 0
        radius: height / 2
        color: cell.open || cell.pressed ? Qt.rgba(cell.ui.accent.r, cell.ui.accent.g, cell.ui.accent.b, 0.16)
             : cell.hovered && cell.hoverable ? Qt.rgba(cell.ui.text.r, cell.ui.text.g, cell.ui.text.b, 0.06)
             : "transparent"
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: cell.iconOnly ? 0 : 6

        Repeater {
            model: cell.iconList
            Item {
                id: slot
                required property var modelData
                required property int index
                width: cell.ui.m.slot
                height: cell.ui.m.height

                Text {
                    id: glyph
                    anchors.centerIn: parent
                    text: typeof slot.modelData === "string" ? slot.modelData : (slot.modelData.name || "")
                    font.family: cell.ui.icons
                    font.pixelSize: cell.ui.m.icon
                    color: typeof slot.modelData === "object" && slot.modelData.color ? slot.modelData.color
                         : cell.tint.a > 0 ? cell.tint : cell.ink
                }

                Rectangle {
                    visible: cell.dot && slot.index === 0
                    width: 6
                    height: 6
                    radius: 3
                    x: glyph.x + glyph.width - 4
                    y: glyph.y + 1
                    color: cell.ui.accent
                }
            }
        }

        Text {
            visible: cell.note !== "" && !cell.iconOnly
            anchors.verticalCenter: parent.verticalCenter
            text: cell.note
            font.family: cell.ui.font
            font.pixelSize: cell.ui.m.text
            color: cell.ui.quiet
        }

        Text {
            id: label
            visible: cell.text !== "" && !cell.iconOnly
            anchors.verticalCenter: parent.verticalCenter
            text: cell.text
            font.family: cell.mono ? cell.ui.mono : cell.ui.font
            font.pixelSize: cell.ui.m.text
            color: cell.ink
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignLeft
            width: Math.max(0, Math.min(cell.maxTextWidth >= 0 ? cell.maxTextWidth : Infinity,
                                        Math.max(implicitWidth, reserveMetrics.advanceWidth)))
        }

        Text {
            visible: cell.after !== "" && !cell.iconOnly
            anchors.verticalCenter: parent.verticalCenter
            text: cell.after
            font.family: cell.ui.font
            font.pixelSize: cell.ui.m.text
            color: cell.ui.quiet
        }
    }

    TextMetrics {
        id: reserveMetrics
        font: label.font
        text: cell.reserve
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: cell.hoverable
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: cell.hoverable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: event => cell.clicked(event.button)
        onWheel: event => cell.wheel(event)
    }
}
