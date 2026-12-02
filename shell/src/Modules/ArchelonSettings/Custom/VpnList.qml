// Wi-Fi & Network › VPN: your VPNs (click one to connect or disconnect), the arrow for
// its options (connect by itself, sign-in, delete), and importing a .ovpn / .conf file.
// NetworkService (state, connect) and VPNService (config, import, delete), both
// NetworkManager through nmcli.
import QtQuick
import Quickshell
import qs.Services
import qs.Modals.FileBrowser
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    property string expanded: ""
    property string armedDelete: ""

    width: parent ? parent.width : 400

    Component.onCompleted: NetworkService.addRef()
    Component.onDestruction: NetworkService.removeRef()

    readonly property bool available: NetworkService.vpnAvailable
    readonly property var profiles: available ? (NetworkService.profiles || []) : []

    function open(p) {
        armedDelete = "";
        if (expanded === p.uuid) {
            expanded = "";
            return;
        }
        expanded = p.uuid;
        VPNService.getConfig(p.uuid);
    }

    Line {
        visible: !list.available
        ui: list.ui
        first: true
        icon: "vpn_key_off"
        title: "VPN isn't available"
        detail: "NetworkManager's VPN support isn't running"
    }
    Line {
        visible: list.available && list.profiles.length === 0
        ui: list.ui
        first: true
        icon: "vpn_key"
        title: "No VPNs yet"
        detail: "Import a WireGuard (.conf) or OpenVPN (.ovpn) file below"
    }

    Repeater {
        model: list.profiles
        Column {
            id: vpn
            required property var modelData
            required property int index
            readonly property string uuid: modelData.uuid || ""
            readonly property bool here: NetworkService.vpnStateForUuid(uuid) === "activated"
            readonly property bool connecting: NetworkService.isVpnConnectingUuid(uuid)
            readonly property bool failed: !connecting && NetworkService.vpnError !== "" && NetworkService.vpnErrorUuid === uuid
            readonly property bool open: list.expanded === uuid && !modelData.transient
            readonly property var config: open ? VPNService.editConfig : null
            width: list.width

            Line {
                ui: list.ui
                first: vpn.index === 0
                icon: vpn.here ? "vpn_lock" : "vpn_key"
                title: vpn.modelData.name || "VPN"
                detail: vpn.connecting ? "Connecting…" : vpn.failed ? NetworkService.vpnError
                      : [vpn.here ? "Connected" : "", VPNService.getVpnTypeFromProfile(vpn.modelData)].filter(x => x).join(" · ")
                active: vpn.here
                busy: vpn.connecting
                buttons: vpn.modelData.transient ? [] : [{ icon: vpn.open ? "expand_less" : "expand_more", key: "more" }]
                onClicked: if (!NetworkService.vpnIsBusy || vpn.connecting) NetworkService.toggleVpn(vpn.uuid)
                onPressed: key => list.open(vpn.modelData)
            }

            // Options, in place.
            Column {
                visible: vpn.open
                width: list.width

                Line {
                    visible: VPNService.configLoading
                    ui: list.ui
                    icon: "hourglass_empty"
                    title: "Loading…"
                    busy: true
                }
                SetToggle {
                    visible: !!vpn.config
                    ui: list.ui
                    label: "Connect by itself"
                    hint: "When this computer goes online"
                    checked: !!(vpn.config && vpn.config.autoconnect)
                    onToggled: on => VPNService.updateConfig(vpn.uuid, { autoconnect: on })
                }
                // Sign-in (not for WireGuard, which uses keys).
                SetField {
                    id: user
                    visible: !!vpn.config && vpn.modelData.type !== "wireguard"
                    ui: list.ui
                    label: "User name"
                    hint: "Enter to save"
                    text: vpn.config ? (vpn.config.username || (vpn.config.data && vpn.config.data.username) || "") : ""
                    onCommitted: t => VPNService.setCredentials(vpn.uuid, t, "", true)
                }
                SetField {
                    visible: !!vpn.config && vpn.modelData.type !== "wireguard"
                    ui: list.ui
                    label: "Password"
                    hint: "Enter to save; kept in the keyring"
                    secret: true
                    placeholder: "Unchanged"
                    onCommitted: t => { if (t) VPNService.setCredentials(vpn.uuid, user.current, t, true); }
                }
                Line {
                    visible: !!vpn.config
                    ui: list.ui
                    icon: "delete"
                    title: list.armedDelete === vpn.uuid ? "Click again to delete " + (vpn.modelData.name || "this VPN") : "Delete this VPN"
                    active: list.armedDelete === vpn.uuid
                    onClicked: {
                        if (list.armedDelete !== vpn.uuid) {
                            list.armedDelete = vpn.uuid;
                            return;
                        }
                        list.armedDelete = "";
                        list.expanded = "";
                        VPNService.deleteVpn(vpn.uuid);
                    }
                }
            }
        }
    }

    Line {
        visible: list.available
        ui: list.ui
        icon: VPNService.importing ? "hourglass_empty" : "add"
        title: VPNService.importing ? "Importing…" : "Import a VPN file…"
        busy: VPNService.importing
        onClicked: if (!VPNService.importing) {
            browser.active = true;
            if (browser.item)
                browser.item.open();
        }
    }

    LazyLoader {
        id: browser
        active: false
        FileBrowserModal {
            browserTitle: "Import a VPN"
            bucket: "vpn"
            filters: VPNService.getFileFilter()
            onAccepted: paths => VPNService.importVpn(paths[0])
            onDialogClosed: Qt.callLater(() => browser.active = false)
        }
    }
}
