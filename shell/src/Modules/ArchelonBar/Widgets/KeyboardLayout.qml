// keyboard_layout_name: the keyboard layout ("US", or its full name unless compact); a click
// switches to the next one.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: KeyboardLayoutService.layoutKnown

    Component.onCompleted: KeyboardLayoutService.consumers++
    Component.onDestruction: KeyboardLayoutService.consumers--

    BarCell {
        id: cell
        ui: root.ui
        icon: root.opt("keyboardLayoutNameShowIcon") ? "keyboard" : ""
        text: root.opt("keyboardLayoutNameCompactMode") ? KeyboardLayoutService.compactLayout : KeyboardLayoutService.currentLayout
        quiet: true
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        KeyboardLayoutService.cycle();
    }
}
