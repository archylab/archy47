// What NetworkManager knows about a connection (addresses, DNS, security, speed).
// Replaces Modals/NetworkInfoModal; PopoutService.networkInfoModal: show() (the
// connection in use), showNetworkInfo(name, data) (`wired` for a cable), hideDialog(), close().
import QtQuick
import Quickshell
import qs.Services
import "views"

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    property bool wired: false
    property string networkName: ""
    readonly property string details: (wired ? NetworkService.networkWiredInfoDetails : NetworkService.networkInfoDetails) || ""

    function show() {
        if (NetworkService.ethernetConnected && NetworkService.ethernetConnectionUuid) {
            const c = (NetworkService.wiredConnections || []).find(x => x.uuid === NetworkService.ethernetConnectionUuid);
            showNetworkInfo(c ? (c.id || c.name || "Cable") : "Cable", { uuid: NetworkService.ethernetConnectionUuid }, true);
        } else if (NetworkService.currentWifiSSID) {
            showNetworkInfo(NetworkService.currentWifiSSID, null, false);
        } else {
            ToastService.showInfo("Not connected to a network");
        }
    }
    function showNetworkInfo(name, data, isWired) {
        if (isWired !== undefined)
            wired = isWired;
        networkName = name || "";
        win.open();
        if (wired)
            NetworkService.fetchWiredNetworkInfo(data ? data.uuid : "");
        else
            NetworkService.fetchNetworkInfo(networkName);
    }
    function hideDialog() {
        win.close();
    }
    function close() {
        win.close();
    }

    DialogWindow {
        id: win
        layer: "archelon:network-info"
        cardWidth: 560
        onDismissed: root.close()
        TextView {
            id: view
            ui: win.ui
            focus: true
            icon: root.wired ? "lan" : "wifi"
            title: root.networkName
            subtitle: "Connection details"
            text: root.details.replace(/\\n/g, "\n") || "Reading…"
            onPressed: key => {
                if (key === "copy")
                    Quickshell.execDetached(["wl-copy", view.text]);
                else
                    root.close();
            }
        }
    }
}
