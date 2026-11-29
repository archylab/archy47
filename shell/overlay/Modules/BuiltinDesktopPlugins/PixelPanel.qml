// Predarch: the frame every Predarch desktop widget uses. Square, 1px accent outline,
// a title strip in the pixel font, theme colours throughout.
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
    radius: 0
    color: Theme.withAlpha(Theme.surfaceContainer, transparency)
    border.width: 1
    border.color: Theme.primary
    clip: true

    Rectangle {
        id: strip
        visible: panel.showTitle
        width: parent.width
        height: visible ? titleRow.implicitHeight + 8 : 0
        color: Theme.withAlpha(Theme.primary, 0.18)

        Row {
            id: titleRow
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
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
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.letterSpacing: 1
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.primary
        }
    }

    Item {
        id: body
        anchors.top: strip.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 10
    }
}
