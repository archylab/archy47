// separator: a thin quiet line between widgets.
import QtQuick
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: 1

    Rectangle {
        anchors.centerIn: parent
        width: 1
        height: Math.round(root.ui.m.height * 0.45)
        color: root.ui.quiet
        opacity: 0.35
    }
}
