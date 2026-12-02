// The control centre's VPN list: click one to connect or disconnect. Adding, importing and
// options live in Settings › Wi-Fi & Network › VPN. NetworkService (NetworkManager through nmcli).
import QtQuick
import qs.Services
import "../ArchelonSettings/Custom"

Column {
    id: list
    property var ui: null
    width: parent ? parent.width : 400

    Component.onCompleted: NetworkService.addRef()
    Component.onDestruction: NetworkService.removeRef()

    readonly property var profiles: NetworkService.vpnAvailable ? (NetworkService.profiles || []) : []

    Line {
        visible: list.profiles.length === 0
        ui: list.ui
        first: true
        icon: "vpn_key_off"
        title: NetworkService.vpnAvailable ? "No VPNs yet" : "VPN isn't available"
        detail: NetworkService.vpnAvailable ? "Add one in Settings" : "NetworkManager's VPN support isn't running"
    }
    Repeater {
        model: list.profiles
        Line {
            required property var modelData
            required property int index
            readonly property bool here: NetworkService.vpnStateForUuid(modelData.uuid) === "activated"
            readonly property bool connecting: NetworkService.isVpnConnectingUuid(modelData.uuid)
            ui: list.ui
            first: index === 0
            icon: here ? "vpn_lock" : "vpn_key"
            title: modelData.name
            detail: connecting ? "Connecting…" : here ? "Connected" : "Not connected"
            active: here
            busy: connecting
            onClicked: if (!NetworkService.vpnIsBusy || connecting) NetworkService.toggleVpn(modelData.uuid)
        }
    }
}
