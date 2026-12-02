// Pick a power mode (power-profiles-daemon), the same list as the control centre's.
// Replaces Modals/PowerProfileModal; PopoutService.powerProfileModal: openCentered(),
// close(), shouldBeVisible (`archelon-shell ipc call power-profile ...`).
import QtQuick
import Quickshell
import "views"
import "../ArchelonControlCenter"

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    function openCentered() { win.open(); }
    function close() { win.close(); }
    function toggle() { win.shown ? win.close() : win.open(); }

    DialogWindow {
        id: win
        layer: "archelon:power-mode"
        cardWidth: 400
        onDismissed: root.close()
        Sheet {
            id: sheet
            ui: win.ui
            focus: true
            icon: "bolt"
            title: "Power mode"
            bodySpacing: 0
            buttons: [{ label: "Close", key: "close", primary: true }]
            onPressed: root.close()
            PowerDetail {
                ui: win.ui
                width: parent.width
            }
        }
    }
}
