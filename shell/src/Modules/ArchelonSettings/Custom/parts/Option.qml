// One setting inside a component: a label (and detail) on the left, its control on the
// right (the children), a 1 px line above unless `first`.
import QtQuick

Item {
    id: opt
    property var ui: null
    property string label: ""
    property string detail: ""
    property bool first: false
    property int indent: 18
    default property alias control: slot.data

    width: parent ? parent.width : 400
    height: detail ? 58 : 48

    Rectangle {
        visible: !opt.first
        x: 16; width: parent.width - 32; height: 1
        color: Qt.rgba(opt.ui.text.r, opt.ui.text.g, opt.ui.text.b, 0.07)
    }
    Column {
        x: opt.indent
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - opt.indent - slot.width - 36
        spacing: 2
        Text { width: parent.width; text: opt.label; font.family: opt.ui.font; font.pixelSize: 14; color: opt.ui.text; elide: Text.ElideRight }
        Text { width: parent.width; visible: !!opt.detail; text: opt.detail; font.family: opt.ui.font; font.pixelSize: 12; color: opt.ui.muted; elide: Text.ElideRight }
    }
    Item {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width
        height: childrenRect.height
    }
}
