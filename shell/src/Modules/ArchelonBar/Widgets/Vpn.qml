// vpn: connected (accent) or not; a click opens the VPN popout, right click connects or
// disconnects.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    BarCell {
        id: cell
        ui: root.ui
        icon: NetworkService.vpnConnected ? "vpn_lock" : "vpn_key_off"
        active: NetworkService.vpnConnected
        quiet: !NetworkService.vpnConnected
        opacity: NetworkService.vpnIsBusy ? 0.5 : 1
        open: root.openFrom(PopoutService.vpnPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        if (NetworkService.vpnIsBusy)
            return;
        if (button === Qt.RightButton) {
            NetworkService.toggleVpn();
            return;
        }
        root.openPopout({
            loader: PopoutService.vpnPopoutLoader,
            triggerSource: "vpn"
        });
    }
}
