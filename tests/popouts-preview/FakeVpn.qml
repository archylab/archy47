// A made-up VPN list for the preview (the real one is Settings' Custom/VpnList.qml).
import QtQuick
import "../../shell/src/Modules/ArchelonSettings/Custom"

Column {
    property var ui: null
    width: parent ? parent.width : 380
    Line { ui: parent.ui; first: true; icon: "vpn_lock"; title: "Office"; detail: "Connected"; active: true }
    Line { ui: parent.ui; icon: "vpn_key"; title: "Mullvad Amsterdam"; detail: "Not connected" }
    Line { ui: parent.ui; icon: "vpn_key"; title: "Home WireGuard"; detail: "Not connected" }
}
