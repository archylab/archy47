// Wi-Fi & Network › Advanced › Mobile data: the switch, each modem (connect or
// disconnect) and the saved mobile profiles (click one to use it). NetworkService
// (NetworkManager and ModemManager through nmcli; nmcli has no signal strength).
import QtQuick
import qs.Services

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    Component.onCompleted: NetworkService.addRef()
    Component.onDestruction: NetworkService.removeRef()

    readonly property bool on: NetworkService.cellularEnabled
    readonly property var modems: NetworkService.cellularDevices || []
    readonly property var profiles: NetworkService.cellularConnections || []

    function signalIcon(s) {
        return s >= 75 ? "signal_cellular_4_bar" : s >= 50 ? "signal_cellular_3_bar" : s >= 25 ? "signal_cellular_2_bar" : s > 0 ? "signal_cellular_1_bar" : "signal_cellular_alt";
    }

    Switchline {
        ui: list.ui
        label: "Mobile data"
        detail: {
            if (!NetworkService.cellularHardwareEnabled)
                return "Turned off by a hardware switch or flight mode";
            if (NetworkService.cellularToggling)
                return list.on ? "Turning off…" : "Turning on…";
            if (!list.on)
                return "Off";
            if (list.modems.length === 0)
                return "No modem found";
            if (NetworkService.cellularConnected)
                return "Connected" + (NetworkService.cellularAccessTech ? " · " + NetworkService.cellularAccessTech : "");
            return "Not connected";
        }
        checked: list.on
        onToggled: if (NetworkService.cellularHardwareEnabled && !NetworkService.cellularToggling) NetworkService.toggleCellularRadio()
    }

    Repeater {
        model: list.on ? list.modems : []
        Line {
            required property var modelData
            ui: list.ui
            icon: modelData.connected ? list.signalIcon(NetworkService.cellularSignalStrength) : "signal_cellular_off"
            title: modelData.name || "Modem"
            detail: [modelData.connected ? "Connected" : modelData.state === "unavailable" ? "No SIM or no signal" : "Not connected",
                     modelData.connected && NetworkService.cellularSignalStrength > 0 ? NetworkService.cellularSignalStrength + "% signal" : "",
                     modelData.ip || ""].filter(x => x).join(" · ")
            active: !!modelData.connected
            buttons: [{ label: modelData.connected ? "Disconnect" : "Connect", key: "toggle" }]
            onPressed: key => modelData.connected ? NetworkService.disconnectCellularDevice(modelData.name) : NetworkService.connectCellular()
        }
    }

    Repeater {
        model: list.on ? list.profiles : []
        Line {
            required property var modelData
            ui: list.ui
            icon: "sim_card"
            title: modelData.id || "Mobile profile"
            detail: modelData.isActive ? "In use" : "Saved profile"
            active: !!modelData.isActive
            buttons: modelData.isActive ? [{ label: "Disconnect", key: "off" }] : []
            onClicked: if (!modelData.isActive) NetworkService.connectToSpecificCellularConfig(modelData.uuid)
            onPressed: key => NetworkService.toggleNetworkConnection("cellular")
        }
    }
}
