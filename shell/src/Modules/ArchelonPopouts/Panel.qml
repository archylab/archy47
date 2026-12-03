// The popouts' ground: Theme.surfaceContainer at the popup transparency, softly rounded,
// with a faint rim of the text colour (no bright outline), no shadow.
import QtQuick

Rectangle {
    property var ui: null
    anchors.fill: parent
    radius: Math.max(ui.radius, 14)
    color: Qt.rgba(ui.surface.r, ui.surface.g, ui.surface.b, ui.alpha ?? 1)
    border.width: 1
    border.color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.09)
}
