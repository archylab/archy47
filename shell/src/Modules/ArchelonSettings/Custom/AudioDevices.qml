// Sound › Output / Input: the devices (click one to use it) and the volume of the one in
// use. AudioService (PipeWire through Quickshell). row.kind: "output" or "input".
import QtQuick
import Quickshell.Services.Pipewire
import qs.Services

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400
    readonly property bool output: (row.kind || "output") === "output"
    readonly property var current: output ? AudioService.sink : AudioService.source
    readonly property var nodes: (AudioService.allNodes || []).filter(n => n.audio && !n.isStream && n.isSink === output
                                                                        && !String(n.name || "").endsWith(".monitor"))

    PwObjectTracker { objects: list.nodes }

    Repeater {
        model: list.nodes
        Line {
            required property var modelData
            required property int index
            ui: list.ui
            icon: list.output ? (/headphone|headset/i.test(modelData.description || "") ? "headphones" : /hdmi|displayport/i.test(modelData.name || "") ? "tv" : "speaker")
                              : (/headset/i.test(modelData.description || "") ? "headset_mic" : "mic")
            title: AudioService.displayName(modelData)
            detail: modelData === list.current ? "In use" : ""
            active: modelData === list.current
            first: index === 0
            onClicked: list.output ? (Pipewire.preferredDefaultAudioSink = modelData) : (Pipewire.preferredDefaultAudioSource = modelData)
        }
    }
    // The volume of the one in use.
    Item {
        visible: !!list.current && !!list.current.audio
        width: list.width
        height: 56
        Rectangle { x: 16; width: parent.width - 32; height: 1; color: Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.07) }
        Text {
            id: muteIcon
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: list.current && list.current.audio && list.current.audio.muted ? (list.output ? "volume_off" : "mic_off") : (list.output ? "volume_up" : "mic")
            font.family: list.ui.iconFont
            font.pixelSize: 22
            color: list.ui.accent
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                        onClicked: list.current.audio.muted = !list.current.audio.muted }
        }
        Item {
            id: track
            anchors.left: muteIcon.right
            anchors.leftMargin: 16
            anchors.right: pct.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 20
            readonly property real v: list.current && list.current.audio ? Math.min(1, list.current.audio.volume) : 0
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2
                        color: Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.14) }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * track.v; height: 4; radius: 2; color: list.ui.accent }
            Rectangle { width: 16; height: 16; radius: 8; anchors.verticalCenter: parent.verticalCenter
                        x: (parent.width - width) * track.v; color: list.ui.accent; border.color: list.ui.surface; border.width: 2 }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                function setAt(x) { list.current.audio.volume = Math.max(0, Math.min(1, (x - 6) / track.width)); }
                onPressed: m => setAt(m.x)
                onPositionChanged: m => { if (pressed) setAt(m.x); }
            }
        }
        Text {
            id: pct
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            horizontalAlignment: Text.AlignRight
            text: Math.round(track.v * 100) + "%"
            font.family: list.ui.mono
            font.pixelSize: 12
            color: list.ui.muted
        }
    }
}
