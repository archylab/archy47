// A settings line with a slider on the right: label, value between `from` and `to` in
// `step`s, shown by `format`. The value follows the pointer while dragging and is handed
// over once, on release (`committed(v)`), so services that save or reapply aren't flooded.
import QtQuick

Item {
    id: row

    property var ui: null
    property string label: ""
    property string hint: ""
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property var format: v => String(v)
    property bool first: false

    signal committed(real v)

    property real dragValue: value
    property bool dragging: false
    readonly property real shown: dragging ? dragValue : value
    readonly property real t: to > from ? Math.max(0, Math.min(1, (shown - from) / (to - from))) : 0

    function valueAt(frac) {
        const raw = from + Math.max(0, Math.min(1, frac)) * (to - from);
        const v = Math.round(raw / step) * step;
        return Math.max(from, Math.min(to, Number(v.toFixed(4))));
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
        width: Math.max(80, parent.width - 36 - control.width - 16)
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
    Item {
        id: control
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(260, row.width * 0.5)
        height: 30
        Text {
            id: valueText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 64
            horizontalAlignment: Text.AlignRight
            text: row.format(row.shown)
            font.family: row.ui.mono
            font.pixelSize: 12
            color: row.ui.muted
        }
        Item {
            id: track
            anchors.left: parent.left
            anchors.right: valueText.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 20
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4
                radius: 2
                color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.14)
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * row.t
                height: 4
                radius: 2
                color: row.ui.accent
            }
            Rectangle {
                width: 16
                height: 16
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                x: (parent.width - width) * row.t
                color: row.ui.accent
                border.color: row.ui.surface
                border.width: 2
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                enabled: row.enabled
                cursorShape: Qt.PointingHandCursor
                function at(mx) { return row.valueAt((mx - 6) / track.width); }
                onPressed: m => { row.dragValue = at(m.x); row.dragging = true; }
                onPositionChanged: m => { if (pressed) row.dragValue = at(m.x); }
                onReleased: {
                    row.dragging = false;
                    if (row.dragValue !== row.value)
                        row.committed(row.dragValue);
                }
                onCanceled: row.dragging = false
            }
        }
    }
}
