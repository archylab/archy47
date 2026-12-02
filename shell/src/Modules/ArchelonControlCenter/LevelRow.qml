// A slider line: the icon (click: mute, for sound), what it is and the device, the value,
// and an arrow to pick the device when it has one.
//   level: { id, icon, label, value, min, max, muted, detail, enabled, iconAction }
import QtQuick

Item {
    id: r
    property var ui: null
    property var level: ({})
    signal moved(real value)
    signal iconClicked()
    signal opened()

    readonly property real lo: level.min ?? 0
    readonly property real hi: Math.max(lo + 1, level.max ?? 100)
    readonly property bool usable: level.enabled !== false
    // While dragging, the line follows the pointer, not the (lagging) service.
    property real dragValue: 0
    readonly property real shown: drag.pressed ? dragValue : (level.value ?? 0)
    readonly property real frac: Math.max(0, Math.min(1, (shown - lo) / (hi - lo)))

    height: 46
    opacity: usable ? 1 : 0.5

    IconButton {
        id: icon
        ui: r.ui
        anchors.verticalCenter: parent.verticalCenter
        icon: r.level.icon || ""
        glyph: 20
        tint: r.level.muted ? r.ui.muted : r.ui.text
        tip: r.level.iconAction || r.level.label || ""
        onClicked: r.iconClicked()
    }
    Text {
        id: label
        anchors.left: icon.right
        anchors.leftMargin: 8
        anchors.right: value.left
        anchors.rightMargin: 8
        y: 5
        text: r.level.label || ""
        font.family: r.ui.font
        font.pixelSize: 12
        color: r.ui.muted
        elide: Text.ElideRight
    }
    Text {
        id: value
        anchors.right: track.right
        y: 5
        text: r.level.muted ? "Muted" : Math.round(r.shown) + (r.level.unit ?? " %")
        font.family: r.ui.mono
        font.pixelSize: 12
        color: r.ui.muted
    }
    Item {
        id: track
        anchors.left: icon.right
        anchors.leftMargin: 8
        anchors.right: more.left    // the arrow's room is kept so the sliders line up
        anchors.rightMargin: 4
        y: 26
        height: 14
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 4
            radius: 2
            color: Qt.rgba(r.ui.text.r, r.ui.text.g, r.ui.text.b, 0.14)
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, (parent.width - 4) * r.frac)
            height: 4
            radius: 2
            color: r.level.muted ? r.ui.muted : r.ui.accent
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: (parent.width - width) * r.frac
            width: 4
            height: drag.pressed || drag.containsMouse ? 14 : 12
            radius: 1
            color: r.level.muted ? r.ui.muted : r.ui.accent
            Behavior on height { NumberAnimation { duration: 90 } }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            anchors.topMargin: -8
            anchors.bottomMargin: -6
            enabled: r.usable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function setAt(x) {
                const f = Math.max(0, Math.min(1, x / track.width));
                r.dragValue = Math.round(r.lo + f * (r.hi - r.lo));
                r.moved(r.dragValue);
            }
            onPressed: m => setAt(m.x)
            onPositionChanged: m => { if (pressed) setAt(m.x); }
            onWheel: w => {
                const step = (r.hi - r.lo) / 20;
                const v = Math.max(r.lo, Math.min(r.hi, (r.level.value ?? 0) + (w.angleDelta.y > 0 ? step : -step)));
                r.moved(Math.round(v));
            }
        }
    }
    IconButton {
        id: more
        ui: r.ui
        opacity: r.level.detail ? 1 : 0
        enabled: !!r.level.detail
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        size: 28
        icon: "chevron_right"
        tip: "Choose the device"
        onClicked: r.opened()
    }
}
