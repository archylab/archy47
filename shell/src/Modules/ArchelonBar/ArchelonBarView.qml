// Archelon Bar: how it looks. Nothing across the screen: each row of widgets (left from the
// left end, right from the right end, centre in the middle) floats in its own rounded
// island, and an empty row draws nothing. Widgets touch: icons keep their own even slots. Plain QtQuick: the widgets come from
// `delegate` (one per entry of leftItems/centerItems/rightItems: bar.js entries), so the shell
// fills it with live widgets and tests/bar-preview with made-up ones.
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: view

    property var ui
    property real transparency: 0.94    // the islands' opacity (the bar config's `transparency`)
    property var leftItems: []
    property var centerItems: []
    property var rightItems: []
    property Component delegate: null
    // Screen capture, just before the clock (the centre's end without one). It isn't one of
    // the configurable widgets, so it shows on every bar: "recording" (a stop button and the
    // time), "shot" or "saved" (a few seconds, a click opens it), or "" (nothing).
    property string capture: ""
    property string captureTime: ""
    signal captureClicked()

    // The three rows, for anchoring popouts to a part of the bar.
    readonly property Item leftPart: leftRow
    readonly property Item centerPart: centerRow
    readonly property int clockAt: view.centerItems.findIndex(e => e && e.id === "clock")
    readonly property var centerBefore: clockAt < 0 ? view.centerItems : view.centerItems.slice(0, clockAt)
    readonly property var centerFrom: clockAt < 0 ? [] : view.centerItems.slice(clockAt)
    readonly property Item rightPart: rightRow
    // How far the left row may reach: up to the centre (or the right row), a gap short.
    // The window title stops there; the centre moves left of the middle, not into the right row.
    readonly property real leftLimit: (centerRow.width > 0 ? centerRow.x : rightRow.x) - ui.m.gap * 2 - island * 2

    // Room inside an island's round ends, beyond the icons' own slots.
    readonly property int island: Math.round(view.ui.m.inset / 2) + 2

    implicitHeight: ui.m.height

    component Island: Rectangle {
        required property Item row
        visible: row.width > 0
        x: row.x - view.island
        y: view.ui.m.inset
        width: row.width + view.island * 2
        height: view.ui.m.pill
        radius: height / 2
        color: Qt.rgba(view.ui.surface.r, view.ui.surface.g, view.ui.surface.b, view.transparency)
        border.width: 1
        border.color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
    }

    Island { row: leftRow }
    Island { row: centerRow }
    Island { row: rightRow }

    Row {
        id: leftRow
        x: view.ui.m.end + view.island
        height: parent.height
        spacing: 0
        Repeater {
            model: view.leftItems
            delegate: view.delegate
        }
    }

    Row {
        id: centerRow
        x: Math.round(Math.min((view.width - width) / 2, rightRow.x - view.ui.m.gap - view.island * 2 - width))
        height: parent.height
        spacing: 0
        Repeater {
            model: view.centerBefore
            delegate: view.delegate
        }
        BarCell {
            visible: view.capture !== ""
            width: visible ? implicitWidth : 0
            ui: view.ui
            icon: view.capture === "recording" ? "stop_circle" : view.capture === "saved" ? "movie" : "screenshot_region"
            tint: view.capture === "recording" ? view.ui.danger : "transparent"
            active: view.capture !== "recording"
            text: view.capture === "recording" ? view.captureTime
                : view.capture === "saved" ? "Recording saved" : "Screenshot copied"
            reserve: view.capture === "recording" ? "00:00" : ""
            mono: view.capture === "recording"
            onClicked: view.captureClicked()
        }
        Repeater {
            model: view.centerFrom
            delegate: view.delegate
        }
    }

    Row {
        id: rightRow
        x: view.width - view.ui.m.end - view.island - width
        height: parent.height
        spacing: 0
        Repeater {
            model: view.rightItems
            delegate: view.delegate
        }
    }
}
