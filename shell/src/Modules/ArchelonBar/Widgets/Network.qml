// network: the connection's icon alone; a click opens the control centre on Wi-Fi.
import QtQuick
import qs.Services
import ".."
import "../bar.js" as Bar

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: NetworkService.networkAvailable

    BarCell {
        id: cell
        ui: root.ui
        icon: Bar.networkIcon({
            toggling: NetworkService.wifiToggling,
            status: NetworkService.networkStatus,
            ethernet: NetworkService.ethernetConnected,
            cellular: NetworkService.cellularConnected,
            wifiIcon: NetworkService.wifiSignalIcon
        })
        quiet: NetworkService.networkStatus === "disconnected"
        open: root.openFrom(PopoutService.controlCenterLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        root.bar.openControlCenter(root, root.section, "wifi");
    }
}
