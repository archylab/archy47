// An on-screen indicator: an icon with a level bar (volume, brightness) or a few words
// (Caps Lock on, the keyboard layout, a power mode). Plain QtQuick; ArchelonOsd.qml fills it.
import QtQuick

Rectangle {
    id: osd

    property var ui: ({})
    property string icon: ""
    property string label: ""       // words, for indicators without a level
    property real level: -1         // 0..1 fills the bar; -1: no bar
    property string valueText: ""   // "64%"
    property bool showValue: false
    property bool vertical: false
    property bool lit: true         // accent on the icon when the thing is on
    property bool muted: false      // the level is there but silenced

    function c(name, fallback) { return ui && ui[name] !== undefined ? ui[name] : fallback; }
    readonly property bool hasBar: level >= 0
    readonly property bool valueShown: hasBar && (showValue || muted) && valueText !== ""

    implicitWidth: vertical ? 44 : (hasBar ? 260 : Math.min(360, Math.max(150, words.implicitWidth + 64)))
    implicitHeight: vertical ? (hasBar ? 210 : 44) : 44
    radius: c("radius", 2)
    color: c("surface", "#141012")
    border.width: 1
    border.color: c("line", "#800ea5e9")

    Text {
        id: glyph
        x: osd.vertical ? (osd.width - width) / 2 : 12
        y: osd.vertical ? osd.height - height - 12 : (osd.height - height) / 2
        width: 20; height: 20
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: osd.icon
        font.family: osd.c("icons", "Material Symbols Rounded")
        font.pixelSize: 20
        color: osd.muted ? osd.c("quiet", "#9c8b8d") : (osd.lit && !osd.hasBar ? osd.c("accent", "#0ea5e9") : osd.c("text", "#f0dede"))
    }

    // Words (no level).
    Text {
        id: words
        visible: !osd.hasBar && !osd.vertical
        anchors.left: glyph.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: osd.label
        elide: Text.ElideRight
        font.family: osd.c("font", "Inter")
        font.pixelSize: 13
        font.weight: Font.Medium
        color: osd.c("text", "#f0dede")
    }

    // The level: a thin track, filled in the accent (quiet when muted).
    Rectangle {
        id: track
        visible: osd.hasBar
        readonly property real thick: 4
        x: osd.vertical ? (osd.width - thick) / 2 : glyph.x + glyph.width + 12
        y: osd.vertical ? (osd.valueShown ? 34 : 14) : (osd.height - thick) / 2
        width: osd.vertical ? thick : osd.width - x - (osd.valueShown ? 52 : 16)
        height: osd.vertical ? glyph.y - y - 12 : thick
        radius: Math.min(osd.c("radius", 2), thick / 2)
        color: Qt.rgba(1, 1, 1, 0.1)
        Rectangle {
            readonly property real f: Math.max(0, Math.min(1, osd.level))
            x: 0
            y: osd.vertical ? parent.height * (1 - f) : 0
            width: osd.vertical ? parent.width : parent.width * f
            height: osd.vertical ? parent.height * f : parent.height
            radius: parent.radius
            color: osd.muted ? osd.c("quiet", "#9c8b8d") : osd.c("accent", "#0ea5e9")
            Behavior on width { enabled: !osd.vertical; NumberAnimation { duration: 80 } }
            Behavior on height { enabled: osd.vertical; NumberAnimation { duration: 80 } }
        }
    }

    Text {
        visible: osd.valueShown
        x: osd.vertical ? 0 : osd.width - 48
        y: osd.vertical ? 10 : 0
        width: osd.vertical ? osd.width : 38
        height: osd.vertical ? 18 : osd.height
        horizontalAlignment: osd.vertical ? Text.AlignHCenter : Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        text: osd.valueText
        font.family: osd.c("font", "Inter")
        font.pixelSize: osd.vertical ? 11 : 12
        font.features: { "tnum": 1 }
        color: osd.c("quiet", "#9c8b8d")
    }
}
