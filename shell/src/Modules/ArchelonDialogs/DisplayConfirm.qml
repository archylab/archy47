// After display settings change: "Keep these display settings?" on every screen, with a
// countdown. Nothing pressed in 15 s (a screen gone black, a resolution you can't read)
// goes back by itself; Esc or a click outside goes back too. Replaces
// Modals/DisplayConfirmationModal (which nothing opened any more): this one listens to
// DisplayConfigState.changesApplied itself, wherever the change came from.
// Settings' own Keep / Go back row works alongside; whichever answers first wins.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Common
import qs.Modules.DisplayConfig
import "views"

Scope {
    id: root
    readonly property int seconds: 15
    property bool asking: false
    property int left: seconds
    property var changes: []

    function keep() {
        if (!asking)
            return;
        asking = false;
        tick.stop();
        DisplayConfigState.confirmChanges(SessionData.activeDisplayProfile[CompositorService.compositor] || "");
    }
    function revert() {
        if (!asking)
            return;
        asking = false;
        tick.stop();
        DisplayConfigState.revertChanges();
    }

    Connections {
        target: DisplayConfigState
        function onChangesApplied(descriptions) {
            root.changes = descriptions || [];
            root.left = root.seconds;
            root.asking = true;
            tick.restart();
        }
        function onChangesConfirmed() { root.asking = false; tick.stop(); }
        function onChangesReverted() { root.asking = false; tick.stop(); }
    }
    // The timer lives here, not in a window: screens coming and going can't stop it.
    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            root.left--;
            if (root.left <= 0)
                root.revert();
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: root.asking
            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: -1
            WlrLayershell.namespace: "archelon:display-confirm"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: Qt.rgba(0, 0, 0, 0.32)
            readonly property var ui: ({
                surface: Theme.surfaceContainer, text: Theme.surfaceText, muted: Theme.surfaceVariantText,
                accent: Theme.primary, onAccent: Theme.primaryText, danger: Theme.error,
                font: Theme.fontFamily, mono: Theme.monoFontFamily, iconFont: Fonts.icons, radius: Theme.cornerRadius
            })
            MouseArea { anchors.fill: parent; onClicked: root.revert() }
            Rectangle {
                width: Math.min(440, win.width - 32)
                height: view.height
                anchors.centerIn: parent
                radius: win.ui.radius
                color: win.ui.surface
                border.width: 1
                border.color: Qt.rgba(win.ui.accent.r, win.ui.accent.g, win.ui.accent.b, 0.6)
                MouseArea { anchors.fill: parent; onClicked: {} }
                CountdownView {
                    id: view
                    ui: win.ui
                    focus: true
                    icon: "monitor"
                    title: "Keep these display settings?"
                    seconds: root.seconds
                    remaining: root.left
                    changes: root.changes
                    onPressed: key => key === "keep" ? root.keep() : root.revert()
                }
            }
            onVisibleChanged: if (visible) view.forceActiveFocus()
        }
    }
}
