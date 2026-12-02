// A one-line text box. `accepted` on Enter (or when it loses focus, with `commitOnBlur`).
import QtQuick

Rectangle {
    id: box
    property var ui: null
    property alias text: input.text
    property string placeholder: ""
    property bool password: false
    property bool mono: false
    property bool commitOnBlur: false
    readonly property alias editing: input.activeFocus
    signal accepted(string text)
    signal edited(string text)

    function takeFocus() { input.forceActiveFocus(); }

    width: 200
    height: 32
    radius: ui.radius
    color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.07)
    border.color: input.activeFocus ? ui.accent : "transparent"

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        font.family: box.mono ? box.ui.mono : box.ui.font
        font.pixelSize: 13
        color: box.ui.text
        clip: true
        selectByMouse: true
        echoMode: box.password ? TextInput.Password : TextInput.Normal
        onAccepted: box.accepted(text)
        onTextEdited: box.edited(text)
        onActiveFocusChanged: if (!activeFocus && box.commitOnBlur) box.accepted(text)
        Text {
            visible: !input.text
            anchors.verticalCenter: parent.verticalCenter
            text: box.placeholder
            font: input.font
            color: box.ui.muted
        }
    }
}
