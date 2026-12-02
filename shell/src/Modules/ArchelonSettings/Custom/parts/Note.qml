// A line of muted explanation inside a component (wraps), with the usual side padding.
import QtQuick

Item {
    id: note
    property var ui: null
    property string text: ""
    property color color: ui ? ui.muted : "gray"
    width: parent ? parent.width : 400
    height: t.implicitHeight + 20
    Text {
        id: t
        x: 18; y: 10
        width: note.width - 36
        text: note.text
        wrapMode: Text.WordWrap
        font.family: note.ui.font
        font.pixelSize: 13
        color: note.color
    }
}
