// Predarch: the card every Predarch desktop widget sits on. Frosted glass on the shell's
// surface colour, the shell's corner radius, a faint light hairline with a brighter top
// edge (light catching the glass), and a small, quiet caption instead of a header bar.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: card

    property string title: ""
    // Optional text on the right of the caption (a date, a status).
    property string detail: ""
    property real transparency: 0.72
    property bool showTitle: title !== ""
    property real padding: 20
    default property alias content: body.data

    anchors.fill: parent
    radius: Theme.cornerRadius
    color: Theme.withAlpha(Theme.hostSurface, transparency)
    border.width: 1
    border.color: Theme.withAlpha(Theme.surfaceText, 0.08)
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
            GradientStop { position: 0.5; color: Theme.withAlpha(Theme.surfaceText, 0.10) }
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

        StyledText {
            id: caption
            anchors.left: parent.left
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
