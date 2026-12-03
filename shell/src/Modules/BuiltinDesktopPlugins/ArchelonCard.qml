// Archelon: the card every Archelon desktop widget sits on. Frosted glass (the compositor
// blurs what's behind it: HyprlandService's desktop-widget layer rule) on the shell's
// surface colour, softly rounded corners, a faint light hairline with a brighter top edge
// (light catching the glass), and a small, quiet caption instead of a header bar.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Widgets

Rectangle {
    id: card

    property string title: ""
    // Optional text on the right of the caption (a date, a status).
    property string detail: ""
    // Optional mark before the title ("github", "gitlab", an agent's maker: AgentMark).
    property string mark: ""
    property real transparency: 0.72
    property bool showTitle: title !== ""
    property real padding: 20
    default property alias content: body.data

    anchors.fill: parent
    // Rounder than windows: cards are small, and sit on the wallpaper.
    radius: Math.max(16, Theme.windowRadius + 8)
    color: Theme.withAlpha(Theme.hostSurface, transparency * 0.85)
    border.width: 1
    border.color: Theme.withAlpha(Theme.surfaceText, 0.10)
    clip: true

    // Top-edge highlight: a hairline that fades out towards the sides.
    Rectangle {
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - card.radius * 2
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.withAlpha(Theme.surfaceText, 0.18) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    Item {
        id: header
        visible: card.showTitle
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: card.padding - 2
        anchors.leftMargin: card.padding
        anchors.rightMargin: card.padding
        height: visible ? caption.implicitHeight : 0

        AgentMark {
            id: brand
            visible: card.mark !== ""
            anchors.left: parent.left
            anchors.verticalCenter: caption.verticalCenter
            agent: card.mark
            size: 13
            ink: Theme.withAlpha(Theme.surfaceText, 0.8)
        }
        StyledText {
            id: caption
            anchors.left: brand.visible ? brand.right : parent.left
            anchors.leftMargin: brand.visible ? 7 : 0
            anchors.right: detailText.left
            anchors.rightMargin: 8
            text: card.title
            color: Theme.withAlpha(Theme.surfaceText, 0.55)
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.Medium
            font.letterSpacing: 0.4
            wrapMode: Text.NoWrap
        }
        StyledText {
            id: detailText
            anchors.right: parent.right
            anchors.baseline: caption.baseline
            text: card.detail
            color: Theme.withAlpha(Theme.surfaceText, 0.4)
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.NoWrap
        }
    }

    Item {
        id: body
        anchors.top: card.showTitle ? header.bottom : parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: card.padding
        anchors.topMargin: card.showTitle ? 12 : card.padding
    }
}
