// Keep a change or go back, going back by itself when the time runs out (a display
// change that left you with a black screen undoes itself). A bar shows the time left.
import QtQuick

Sheet {
    id: view
    property int seconds: 15
    property int remaining: 15
    property var changes: []          // lines saying what changed

    subtitle: "Going back in " + remaining + " s unless you keep it"
    buttons: [{ label: "Go back", key: "revert" }, { label: "Keep", key: "keep", primary: true }]

    Repeater {
        model: view.changes.slice(0, 6)
        Label {
            required property string modelData
            ui: view.ui
            text: modelData
            muted: true
            size: 12
        }
    }
    Rectangle {
        width: parent.width
        height: 3
        radius: 1
        color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.1)
        Rectangle {
            width: parent.width * Math.max(0, view.remaining) / Math.max(1, view.seconds)
            height: parent.height
            radius: 1
            color: view.ui.accent
            Behavior on width { NumberAnimation { duration: 1000 } }
        }
    }
}
