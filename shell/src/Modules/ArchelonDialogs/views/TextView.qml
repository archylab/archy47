// A block of read-only text (network details), scrolling when it's long, selectable.
import QtQuick

Sheet {
    id: view
    property string text: ""
    property int maxBodyHeight: 380

    buttons: [{ label: "Copy", key: "copy" }, { label: "Close", key: "close", primary: true }]

    Rectangle {
        width: parent.width
        height: Math.min(view.maxBodyHeight, detail.contentHeight + 24)
        radius: view.ui.radius
        color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.05)
        Flickable {
            anchors.fill: parent
            anchors.margins: 12
            contentHeight: detail.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: detail
                width: parent.width
                text: view.text
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                font.family: view.ui.mono
                font.pixelSize: 12
                color: view.ui.text
                selectionColor: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.4)
            }
        }
    }
}
