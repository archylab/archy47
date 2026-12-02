// A settings line with a text field on the right: label, `text`, `placeholder`.
// `committed(text)` on Enter or when the field loses focus (only if it changed);
// Esc puts the old text back (`cancelled()`).
import QtQuick

Item {
    id: row

    property var ui: null
    property string label: ""
    property string hint: ""
    property string text: ""
    property string placeholder: ""
    property bool mono: false
    property bool secret: false
    readonly property alias current: field.text   // what's typed now
    property real fieldWidth: 200
    property bool first: false

    signal committed(string text)
    signal cancelled()

    function focusField() {
        field.forceActiveFocus();
        field.selectAll();
    }

    width: parent ? parent.width : 400
    height: hint ? 62 : 52
    opacity: enabled ? 1 : 0.45

    Rectangle {
        visible: !row.first
        x: 16
        width: parent.width - 32
        height: 1
        color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.07)
    }
    Column {
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(60, parent.width - 36 - box.width - 16)
        spacing: 3
        Text {
            width: parent.width
            text: row.label
            font.family: row.ui.font
            font.pixelSize: 14
            color: row.ui.text
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: !!row.hint
            text: row.hint
            font.family: row.ui.font
            font.pixelSize: 12
            color: row.ui.muted
            elide: Text.ElideRight
        }
    }
    Rectangle {
        id: box
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(row.fieldWidth, row.width * 0.55)
        height: 30
        radius: row.ui.radius
        color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.07)
        border.color: field.activeFocus ? row.ui.accent : "transparent"
        TextInput {
            id: field
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: row.text
            enabled: row.enabled
            font.family: row.mono ? row.ui.mono : row.ui.font
            font.pixelSize: 13
            color: row.ui.text
            selectionColor: Qt.rgba(row.ui.accent.r, row.ui.accent.g, row.ui.accent.b, 0.4)
            clip: true
            selectByMouse: true
            echoMode: row.secret ? TextInput.Password : TextInput.Normal
            onEditingFinished: if (text !== row.text) row.committed(text)
            Keys.onEscapePressed: { text = row.text; focus = false; row.cancelled(); }
            Text {
                visible: !field.text && !!row.placeholder
                anchors.verticalCenter: parent.verticalCenter
                text: row.placeholder
                font: field.font
                color: row.ui.muted
            }
        }
    }
}
