// bluetooth: on, off or connected; a click opens the control centre on Bluetooth.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: BluetoothService.available

    BarCell {
        id: cell
        ui: root.ui
        icon: !BluetoothService.enabled ? "bluetooth_disabled" : BluetoothService.connected ? "bluetooth_connected" : "bluetooth"
        quiet: !BluetoothService.enabled
        open: root.openFrom(PopoutService.controlCenterLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        root.bar.openControlCenter(root, root.section, "bluetooth");
    }
}
