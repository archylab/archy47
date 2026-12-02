// A popout's title line: an icon, the title, a quiet note, and on the right an optional
// Settings link.
import QtQuick

Item {
    id: h
    property var ui: null
    property string icon: ""
    property string title: ""
    property string note: ""
    property string link: ""        // the link's text ("" for none)
    signal linkClicked()

    width: parent ? parent.width : 300
    height: 32

    Text {
        id: glyph
        visible: !!h.icon
        anchors.verticalCenter: parent.verticalCenter
        text: h.icon
        font.family: h.ui.iconFont
        font.pixelSize: 20
        color: h.ui.accent
    }
    Column {
        anchors.left: h.icon ? glyph.right : parent.left
        anchors.leftMargin: h.icon ? 10 : 0
        anchors.right: btn.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        Text {
            width: parent.width
            text: h.title
            font.family: h.ui.font
            font.pixelSize: 14
            font.weight: Font.DemiBold
            color: h.ui.text
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: !!h.note
            text: h.note
            font.family: h.ui.font
            font.pixelSize: 12
            color: h.ui.muted
            elide: Text.ElideRight
        }
    }
    TextButton {
        id: btn
        ui: h.ui
        visible: !!h.link
        width: visible ? implicitWidth : 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: h.link
        onClicked: h.linkClicked()
    }
}
