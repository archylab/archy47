// The process monitor in a window of its own (Super + M). Replaces Modals/ProcessListModal;
// PopoutService.processListModal and `archelon-shell ipc call processlist ...`: show(), hide(),
// toggle(), focusOrToggle(), visible.
import QtQuick
import Quickshell

Scope {
    id: root
    readonly property bool visible: win.shown
    readonly property bool shouldBeVisible: win.shown

    function show() {
        win.open();
        Qt.callLater(panel.focusInput);
    }
    function hide() { win.close(); }
    function toggle() { win.shown ? hide() : show(); }
    function focusOrToggle() { toggle(); }

    DialogWindow {
        id: win
        layer: "archelon:process-monitor"
        cardWidth: 720
        onDismissed: root.hide()
        ProcessPanel {
            id: panel
            ui: win.ui
            focus: true
            active: win.shown
            buttons: [{ label: "Close", key: "close", primary: true }]
            onPressed: root.hide()
        }
    }
}
