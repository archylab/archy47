// Predarch: the frame every Predarch desktop widget uses. A soft rounded card on the
// shell's surface colour, a hairline outline, and a quiet icon + title header.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: panel

    property string title: ""
    property string icon: ""
    property real transparency: 0.8
    property bool showTitle: true
    default property alias content: body.data

    anchors.fill: parent
    radius: 14
    color: Theme.withAlpha(Theme.hostSurface, transparency)
    border.width: 1
    border.color: Theme.withAlpha(Theme.outline, 0.18)
    clip: true

    Row {
        id: header
        visible: panel.showTitle
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: 12
        anchors.leftMargin: 14
        height: visible ? implicitHeight : 0
        spacing: 6

        DIcon {
            visible: panel.icon !== ""
            name: panel.icon
            size: Theme.fontSizeMedium
            color: Theme.primary
            anchors.verticalCenter: parent.verticalCenter
        }
        StyledText {
            text: panel.title.toUpperCase()
            color: Theme.surfaceVariantText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.letterSpacing: 1
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Item {
        id: body
        anchors.top: panel.showTitle ? header.bottom : parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 14
        anchors.topMargin: panel.showTitle ? 10 : 14
    }
}
