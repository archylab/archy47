// Wi-Fi & Network › Wi-Fi: the switch, the network you're on, and the rest by signal.
// Clicking a network connects (asking for its password the first time); saved ones can
// be forgotten. NetworkService (NetworkManager through nmcli).
// With row.show "hotspot" (Advanced › Hotspot) it's the hotspot instead: the switch, its
// name and its password (a NetworkManager access-point profile called "Hotspot").
import QtQuick
import qs.Services
import qs.Modules.Network
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    Component.onCompleted: { NetworkService.addRef(); NetworkService.scanWifi(); loadHotspotPassword(); }
    Component.onDestruction: NetworkService.removeRef()

    function bars(s) { return s >= 75 ? "signal_wifi_4_bar" : s >= 50 ? "network_wifi_3_bar" : s >= 25 ? "network_wifi_2_bar" : "network_wifi_1_bar"; }
    readonly property var networks: (NetworkService.wifiNetworks || []).slice()
        .filter(n => n.ssid)
        .sort((a, b) => (b.ssid === NetworkService.currentWifiSSID) - (a.ssid === NetworkService.currentWifiSSID)
                        || (b.saved ? 1 : 0) - (a.saved ? 1 : 0) || (b.signal || 0) - (a.signal || 0))

    readonly property bool hotspot: (row && row.show) === "hotspot"

    Switchline {
        visible: !list.hotspot
        ui: list.ui
        label: "Wi-Fi"
        detail: !NetworkService.networkAvailable ? "NetworkManager isn't running" : !NetworkService.wifiAvailable ? "No Wi-Fi adapter"
                : !NetworkService.wifiEnabled ? "Off" : NetworkService.wifiConnected ? "Connected to " + NetworkService.currentWifiSSID
                : NetworkService.isScanning ? "Looking for networks…" : "Not connected"
        checked: NetworkService.wifiEnabled
        onToggled: NetworkService.toggleWifiRadio()
    }
    Repeater {
        model: NetworkService.wifiEnabled && !list.hotspot ? list.networks : []
        Line {
            id: net
            required property var modelData
            readonly property bool here: modelData.ssid === NetworkService.currentWifiSSID
            readonly property bool connecting: NetworkService.isWifiConnecting && NetworkService.connectingSSID === modelData.ssid
            ui: list.ui
            icon: list.bars(modelData.signal || 0)
            title: modelData.ssid
            detail: connecting ? "Connecting…" : here ? "Connected" : [modelData.saved ? "Saved" : "", modelData.secured ? "" : "Open"].filter(x => x).join(" · ")
            active: here
            busy: connecting
            first: false
            buttons: (here ? [{ label: "Disconnect", key: "disconnect" }] : [])
                     .concat(modelData.saved || here ? [{ icon: "delete", key: "forget" }] : [])
            onClicked: if (!here) WifiConnectionActions.connectToNetwork(modelData, { connected: false })
            onPressed: key => {
                if (key === "disconnect") NetworkService.disconnectWifi();
                else if (key === "forget") NetworkService.forgetWifiNetwork(modelData.ssid);
            }
        }
    }
    Line {
        visible: NetworkService.wifiEnabled && !list.hotspot
        ui: list.ui
        icon: "add"
        title: "Join a hidden network…"
        onClicked: PopoutService.showHiddenNetworkModal()
    }

    // ── Hotspot ──
    property string hotspotPassword: ""
    function loadHotspotPassword() {
        if (list.hotspot && NetworkService.hotspotConfigured)
            NetworkService.getHotspotSecrets(r => list.hotspotPassword = r.result ? (r.result.password || "") : "");
    }
    Connections {
        target: NetworkService
        function onHotspotConfiguredChanged() { list.loadHotspotPassword(); }
    }
    function newPassword() {
        const chars = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789";
        let p = "";
        for (let i = 0; i < 12; i++)
            p += chars[Math.floor(Math.random() * chars.length)];
        return p;
    }
    function configure(name, password, start) {
        NetworkService.configureHotspot(name, password, NetworkService.hotspotDevice, NetworkService.hotspotBand, r => {
            if (r.error)
                return;
            list.hotspotPassword = password;
            if (start || NetworkService.hotspotEnabled)
                NetworkService.startHotspot();
        });
    }

    Switchline {
        visible: list.hotspot
        ui: list.ui
        label: "Hotspot"
        detail: {
            const n = NetworkService;
            if (!n.networkAvailable)
                return "NetworkManager isn't running";
            if (n.wifiDevices.length === 0)
                return "No Wi-Fi adapter";
            if (!n.hotspotSupported)
                return "This Wi-Fi adapter can't share a connection";
            if (!n.wifiEnabled)
                return "Turn Wi-Fi on first";
            if (n.hotspotBusy || n.hotspotActivating)
                return "Starting…";
            if (n.hotspotEnabled)
                return "Sharing as " + n.hotspotSSID;
            return n.hotspotWouldDisconnectWifi ? "Off · turning it on disconnects Wi-Fi" : "Off";
        }
        checked: NetworkService.hotspotEnabled || NetworkService.hotspotActivating
        onToggled: on => {
            const n = NetworkService;
            if (!on)
                n.stopHotspot();
            else if (!n.hotspotSupported || !n.wifiEnabled)
                return;
            else if (!n.hotspotConfigured)
                list.configure("Archelon", list.newPassword(), true);
            else
                n.startHotspot();
        }
    }
    SetField {
        visible: list.hotspot && NetworkService.hotspotSupported
        ui: list.ui
        label: "Name"
        hint: "Enter to save"
        text: NetworkService.hotspotSSID || "Archelon"
        onCommitted: t => { if (t.trim()) list.configure(t.trim(), list.hotspotPassword || list.newPassword(), false); }
    }
    SetField {
        visible: list.hotspot && NetworkService.hotspotSupported
        ui: list.ui
        label: "Password"
        hint: "At least 8 characters; Enter to save"
        mono: true
        text: list.hotspotPassword
        onCommitted: t => {
            if (t.length >= 8)
                list.configure(NetworkService.hotspotSSID || "Archelon", t, false);
            else
                ToastService.showError("The hotspot's password needs at least 8 characters");
        }
    }
}
