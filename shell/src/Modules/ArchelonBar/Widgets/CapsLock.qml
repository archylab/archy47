// capsLockIndicator: shown only while Caps Lock is on.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: LockKeyState.capsLock

    BarCell {
        id: cell
        ui: root.ui
        icon: "shift_lock"
        active: true
        hoverable: false
    }
}
