// The popouts' ground: Theme.surfaceContainer at the popup transparency, a thin accent
// outline, the small corner radius, no shadow (Archelon's Agent look, as the control centre).
import QtQuick

Rectangle {
    property var ui: null
    anchors.fill: parent
    radius: ui.radius
    color: Qt.rgba(ui.surface.r, ui.surface.g, ui.surface.b, ui.alpha ?? 1)
    border.width: 1
    border.color: Qt.rgba(ui.accent.r, ui.accent.g, ui.accent.b, 0.55)
}
