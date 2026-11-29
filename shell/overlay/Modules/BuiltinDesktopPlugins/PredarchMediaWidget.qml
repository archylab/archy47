// Predarch desktop widget: what's playing, with pixelated cover art and controls.
import QtQuick
import Quickshell.Services.Mpris
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 340
    property real widgetHeight: 150
    property real defaultWidth: 340
    property real defaultHeight: 150
    property real minWidth: 260
    property real minHeight: 120
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    readonly property MprisPlayer player: MprisController.activePlayer

    PixelPanel {
        title: root.player?.isPlaying ? "Now playing" : "Media"
        icon: "music_note"
        transparency: root.cfg.transparency ?? 0.8

        StyledText {
            anchors.centerIn: parent
            visible: !root.player
            text: "Nothing playing"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
        }

        Row {
            visible: !!root.player
            anchors.fill: parent
            spacing: 12

            Rectangle {
                id: art
                width: parent.height
                height: parent.height
                radius: 8
                color: Theme.withAlpha(Theme.primary, 0.15)
                border.width: 1
                border.color: Theme.withAlpha(Theme.primary, 0.35)
                DIcon {
                    anchors.centerIn: parent
                    visible: cover.status !== Image.Ready
                    name: "album"
                    size: parent.height * 0.5
                    color: Theme.primary
                }
                // Cover art drawn small and scaled up without smoothing: pixel art.
                Image {
                    id: cover
                    anchors.fill: parent
                    anchors.margins: 1
                    source: root.player?.trackArtUrl ?? ""
                    sourceSize.width: 32
                    sourceSize.height: 32
                    smooth: false
                    fillMode: Image.PreserveAspectCrop
                }
            }

            Column {
                width: parent.width - art.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                StyledText {
                    width: parent.width
                    text: root.player?.trackTitle || "Unknown track"
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeLarge
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
                StyledText {
                    width: parent.width
                    text: root.player?.trackArtist || root.player?.identity || ""
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
                Row {
                    spacing: 8
                    topPadding: 4
                    Repeater {
                        model: [
                            {"icon": "skip_previous", "act": () => root.player?.previous(), "on": root.player?.canGoPrevious ?? false},
                            {"icon": root.player?.isPlaying ? "pause" : "play_arrow", "act": () => root.player?.togglePlaying(), "on": root.player?.canTogglePlaying ?? false},
                            {"icon": "skip_next", "act": () => root.player?.next(), "on": root.player?.canGoNext ?? false}
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: 30
                            height: 30
                            radius: 8
                            color: hover.containsMouse ? Theme.primary : "transparent"
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.primary, 0.35)
                            opacity: modelData.on ? 1 : 0.4
                            DIcon {
                                anchors.centerIn: parent
                                name: parent.modelData.icon
                                size: 18
                                color: hover.containsMouse ? Theme.onPrimary : Theme.primary
                            }
                            MouseArea {
                                id: hover
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: parent.modelData.on
                                cursorShape: Qt.PointingHandCursor
                                onClicked: parent.modelData.act()
                            }
                        }
                    }
                }
            }
        }
    }
}
