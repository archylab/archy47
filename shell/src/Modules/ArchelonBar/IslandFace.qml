// The Island's face: the time in the middle of the bar, which grows into what's happening.
//   resting   the time, and the date beside it, quiet
//   music     the cover, the track, a little equaliser dancing in the accent colour, the time
//   a ping    a new notification: its app and summary for a few seconds, then back
// It swells and settles on a spring; the island around it (ArchelonBarView) follows its
// width. Plain QtQuick: Widgets/Island.qml feeds it live values, tests/bar-preview made-up ones.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

Item {
    id: face

    property var ui
    property string time: "18:42"
    property string date: ""
    // music
    property bool hasMedia: false
    property bool playing: false
    property string title: ""
    property string artist: ""
    property url art: ""
    // a notification, for a moment
    property bool pinging: false
    property string pingApp: ""
    property string pingText: ""
    // pointer
    property bool hovered: false
    property bool open: false
    property bool reduceMotion: false

    readonly property string mode: pinging ? "ping" : hasMedia ? "music" : "clock"
    readonly property Item shown: mode === "ping" ? ping : mode === "music" ? music : clock
    readonly property int padding: Math.round(ui.m.pad * 1.2)

    // Words from players and apps go into styled text: no markup of theirs gets through.
    function esc(t) {
        return String(t || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    implicitHeight: ui.m.height
    implicitWidth: Math.round(shown.implicitWidth + padding * 2)
    Behavior on implicitWidth {
        enabled: !face.reduceMotion
        SpringAnimation { spring: 3.2; damping: 0.32; epsilon: 0.25 }
    }
    clip: true

    // Hover and open: a soft glow inside the island.
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: face.ui.m.inset + 2
        anchors.bottomMargin: face.ui.m.inset + 2
        radius: height / 2
        color: face.open ? Qt.rgba(face.ui.accent.r, face.ui.accent.g, face.ui.accent.b, 0.16)
             : face.hovered ? Qt.rgba(face.ui.text.r, face.ui.text.g, face.ui.text.b, 0.06) : "transparent"
        Behavior on color { ColorAnimation { duration: 160 } }
    }

    // Each look fades and drifts in; the one leaving fades out.
    component Look: Row {
        required property string name
        readonly property bool on: face.mode === name
        anchors.centerIn: parent
        spacing: 9
        opacity: on ? 1 : 0
        scale: on ? 1 : 0.92
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: face.reduceMotion ? 0 : 220; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: face.reduceMotion ? 0 : 320; easing.type: Easing.OutBack } }
    }

    // ---- resting -----------------------------------------------------------------------
    Look {
        id: clock
        name: "clock"

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: face.time
            font.family: face.ui.mono
            font.pixelSize: Math.round(face.ui.m.text * 1.08)
            font.weight: Font.DemiBold
            font.letterSpacing: 0.4
            color: face.ui.text
        }
        Rectangle {
            visible: face.date !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: 3; height: 3; radius: 1.5
            color: face.ui.quiet
            opacity: 0.6
        }
        Text {
            visible: face.date !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: face.date
            font.family: face.ui.font
            font.pixelSize: face.ui.m.text
            color: face.ui.quiet
        }
    }

    // ---- music -------------------------------------------------------------------------
    Look {
        id: music
        name: "music"

        // The cover, rounded; a note on the accent when there's none.
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(face.ui.m.pill * 0.72)
            height: width

            Rectangle {
                anchors.fill: parent
                radius: width * 0.3
                color: Qt.rgba(face.ui.accent.r, face.ui.accent.g, face.ui.accent.b, 0.22)
                Text {
                    anchors.centerIn: parent
                    visible: cover.status !== Image.Ready
                    text: "music_note"
                    font.family: face.ui.icons
                    font.pixelSize: Math.round(parent.width * 0.7)
                    color: face.ui.accent
                }
            }
            Image {
                id: cover
                anchors.fill: parent
                source: face.art
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            Rectangle {
                id: coverMask
                anchors.fill: parent
                radius: width * 0.3
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                anchors.fill: parent
                source: cover
                visible: cover.status === Image.Ready
                maskEnabled: true
                maskSource: coverMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 260)
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: face.artist ? `${face.esc(face.title)}<font color="${face.ui.quiet}">&nbsp;&nbsp;${face.esc(face.artist)}</font>` : face.esc(face.title)
            font.family: face.ui.font
            font.pixelSize: face.ui.m.text
            font.weight: Font.Medium
            color: face.ui.text
        }

        // The equaliser: four bars that dance while it plays and rest when paused.
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: 4
                Rectangle {
                    id: bar
                    required property int index
                    readonly property real rest: 0.28
                    property real level: rest
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: Math.max(3, Math.round(face.ui.m.icon * level))
                    radius: 1.5
                    color: face.ui.accent
                    SequentialAnimation on level {
                        running: face.playing && face.mode === "music" && !face.reduceMotion
                        loops: Animation.Infinite
                        alwaysRunToEnd: false
                        NumberAnimation { to: [0.95, 0.6, 0.85, 0.5][bar.index]; duration: [260, 340, 220, 300][bar.index]; easing.type: Easing.InOutSine }
                        NumberAnimation { to: [0.35, 0.9, 0.3, 0.8][bar.index]; duration: [300, 240, 330, 260][bar.index]; easing.type: Easing.InOutSine }
                        NumberAnimation { to: [0.7, 0.4, 1.0, 0.45][bar.index]; duration: [240, 310, 280, 220][bar.index]; easing.type: Easing.InOutSine }
                    }
                    states: State {
                        when: !face.playing || face.reduceMotion
                        PropertyChanges { bar.level: bar.rest + 0.12 * (bar.index % 2) }
                    }
                    transitions: Transition { NumberAnimation { property: "level"; duration: 260; easing.type: Easing.OutCubic } }
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: face.time
            font.family: face.ui.mono
            font.pixelSize: face.ui.m.text
            color: face.ui.quiet
        }
    }

    // ---- a notification ------------------------------------------------------------------
    Look {
        id: ping
        name: "ping"

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(face.ui.m.pill * 0.72)
            height: width
            radius: width / 2
            color: Qt.rgba(face.ui.accent.r, face.ui.accent.g, face.ui.accent.b, 0.22)
            Text {
                anchors.centerIn: parent
                text: "notifications"
                font.family: face.ui.icons
                font.pixelSize: Math.round(parent.width * 0.68)
                color: face.ui.accent
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 340)
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: face.pingApp ? `<b>${face.esc(face.pingApp)}</b><font color="${face.ui.quiet}">&nbsp;&nbsp;${face.esc(face.pingText)}</font>` : face.esc(face.pingText)
            font.family: face.ui.font
            font.pixelSize: face.ui.m.text
            color: face.ui.text
        }
    }
}
