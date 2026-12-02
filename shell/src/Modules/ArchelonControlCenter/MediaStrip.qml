// What's playing: the cover, title and artist, and previous / play / next.
//   media: { title, artist, art, playing, canPrev, canNext, canPlay }
import QtQuick

Rectangle {
    id: m
    property var ui: null
    property var media: ({})
    signal command(string what)    // "previous", "toggle", "next"

    height: 60
    radius: ui.radius
    color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.05)

    Rectangle {
        id: cover
        x: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 44
        height: 44
        radius: m.ui.radius
        color: Qt.rgba(m.ui.accent.r, m.ui.accent.g, m.ui.accent.b, 0.16)
        clip: true
        Text {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            text: "music_note"
            font.family: m.ui.iconFont
            font.pixelSize: 22
            color: m.ui.accent
        }
        Image {
            id: art
            anchors.fill: parent
            source: m.media.art || ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(88, 88)
            visible: status === Image.Ready
        }
    }
    Column {
        anchors.left: cover.right
        anchors.leftMargin: 10
        anchors.right: controls.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
            width: parent.width
            text: m.media.title || "Nothing playing"
            font.family: m.ui.font
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: m.ui.text
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: !!m.media.artist
            text: m.media.artist || ""
            font.family: m.ui.font
            font.pixelSize: 12
            color: m.ui.muted
            elide: Text.ElideRight
        }
    }
    Row {
        id: controls
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        IconButton {
            ui: m.ui; icon: "skip_previous"; size: 30; glyph: 20; tip: "Previous"
            opacity: m.media.canPrev === false ? 0.35 : 1
            onClicked: m.command("previous")
        }
        IconButton {
            ui: m.ui; icon: m.media.playing ? "pause" : "play_arrow"; size: 32; glyph: 22
            filled: true; tip: m.media.playing ? "Pause" : "Play"
            onClicked: m.command("toggle")
        }
        IconButton {
            ui: m.ui; icon: "skip_next"; size: 30; glyph: 20; tip: "Next"
            opacity: m.media.canNext === false ? 0.35 : 1
            onClicked: m.command("next")
        }
    }
}
