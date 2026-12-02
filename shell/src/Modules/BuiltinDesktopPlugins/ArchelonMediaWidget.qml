// Archelon desktop widget: what's playing, with cover art and controls.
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

    ArchelonCard {
        title: root.player?.isPlaying ? "Now playing" : "Media"
        detail: root.player?.identity ?? ""
        transparency: root.cfg.transparency ?? 0.72

        StyledText {
            anchors.centerIn: parent
            visible: !root.player
            text: "Nothing playing"
            color: Theme.withAlpha(Theme.surfaceText, 0.4)
            font.pixelSize: Theme.fontSizeMedium
        }

        Row {
            visible: !!root.player
            anchors.fill: parent
            spacing: 16

            Rectangle {
                id: art
                width: parent.height
                height: parent.height
                radius: Math.max(8, Theme.cornerRadius - 8)
                color: Theme.withAlpha(Theme.surfaceText, 0.06)
                clip: true
                DIcon {
                    anchors.centerIn: parent
                    visible: cover.status !== Image.Ready
                    name: "music_note"
                    size: parent.height * 0.4
                    color: Theme.withAlpha(Theme.surfaceText, 0.35)
                }
                Image {
                    id: cover
                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    sourceSize.width: 256
                    sourceSize.height: 256
                    smooth: true
                    mipmap: true
                    fillMode: Image.PreserveAspectCrop
                }
            }

            Column {
                width: parent.width - art.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                StyledText {
                    width: parent.width
                    text: root.player?.trackTitle || "Unknown track"
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
                StyledText {
                    width: parent.width
                    text: root.player?.trackArtist || ""
                    color: Theme.withAlpha(Theme.surfaceText, 0.55)
                    font.pixelSize: Theme.fontSizeSmall + 1
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
                Row {
                    spacing: 10
                    topPadding: 8
                    Repeater {
                        model: [
                            {"icon": "skip_previous", "main": false, "act": () => root.player?.previous(), "on": root.player?.canGoPrevious ?? false},
                            {"icon": root.player?.isPlaying ? "pause" : "play_arrow", "main": true, "act": () => root.player?.togglePlaying(), "on": root.player?.canTogglePlaying ?? false},
                            {"icon": "skip_next", "main": false, "act": () => root.player?.next(), "on": root.player?.canGoNext ?? false}
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: modelData.main ? 36 : 30
                            height: width
                            radius: width / 2
                            color: modelData.main ? (hover.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary)
                                 : (hover.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.1) : "transparent")
                            opacity: modelData.on ? 1 : 0.35
                            Behavior on color { ColorAnimation { duration: 150 } }
                            DIcon {
                                anchors.centerIn: parent
                                name: parent.modelData.icon
                                size: parent.modelData.main ? 20 : 18
                                color: parent.modelData.main ? Theme.onPrimary : Theme.surfaceText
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
