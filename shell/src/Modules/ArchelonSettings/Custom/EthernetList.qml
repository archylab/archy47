// Wi-Fi & Network › Ethernet: each wired adapter (connected, unplugged, its address);
// click one for its details. Several saved wired profiles show under it, click one to
// use it. NetworkService (NetworkManager through nmcli).
import QtQuick
import qs.Services

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    property string expanded: ""

    width: parent ? parent.width : 400

    Component.onCompleted: NetworkService.addRef()
    Component.onDestruction: NetworkService.removeRef()

    readonly property var devices: NetworkService.ethernetDevices || []
    readonly property var profiles: NetworkService.wiredConnections || []

    function stateText(d) {
        switch (d.state) {
        case "activated": return "Connected";
        case "disconnected": return "Not connected";
        case "unavailable": return "No cable";
        case "unmanaged": return "Not managed";
        default: return d.state ? String(d.state).replace(/^./, c => c.toUpperCase()) : "Unknown";
        }
    }

    Line {
        visible: list.devices.length === 0
        ui: list.ui
        first: true
        icon: "lan"
        title: "No wired adapter"
        detail: "Plug in a USB or Thunderbolt adapter to use a cable"
    }

    Repeater {
        model: list.devices
        Column {
            id: dev
            required property var modelData
            required property int index
            readonly property bool open: list.expanded === modelData.name
            width: list.width

            Line {
                ui: list.ui
                first: dev.index === 0
                icon: "lan"
                title: dev.modelData.name || "Wired"
                detail: [list.stateText(dev.modelData), dev.modelData.connected ? (dev.modelData.ip || "") : "",
                         dev.modelData.connected && dev.modelData.speed > 0 ? dev.modelData.speed + " Mb/s" : ""].filter(x => x).join(" · ")
                active: !!dev.modelData.connected
                buttons: (dev.modelData.connected ? [{ label: "Disconnect", key: "disconnect" }]
                          : dev.modelData.state === "disconnected" && !NetworkService.ethernetConnected ? [{ label: "Connect", key: "connect" }] : [])
                         .concat([{ icon: dev.open ? "expand_less" : "expand_more", key: "more" }])
                onClicked: list.expanded = dev.open ? "" : dev.modelData.name
                onPressed: key => {
                    if (key === "disconnect")
                        NetworkService.disconnectEthernetDevice(dev.modelData.name);
                    else if (key === "connect")
                        NetworkService.toggleNetworkConnection("ethernet");
                    else
                        list.expanded = dev.open ? "" : dev.modelData.name;
                }
            }
            // Details, in place.
            Column {
                visible: dev.open
                x: 54
                width: list.width - 72
                bottomPadding: 12
                spacing: 4
                Repeater {
                    model: dev.open ? [["Address", dev.modelData.ip], ["Speed", dev.modelData.speed > 0 ? dev.modelData.speed + " Mb/s" : ""],
                                       ["Hardware address", dev.modelData.hwAddress], ["Driver", dev.modelData.driver],
                                       ["State", list.stateText(dev.modelData)]].filter(f => !!f[1]) : []
                    Row {
                        required property var modelData
                        spacing: 12
                        Text {
                            width: 130
                            text: modelData[0]
                            font.family: list.ui.font
                            font.pixelSize: 12
                            color: list.ui.muted
                        }
                        Text {
                            text: modelData[1]
                            font.family: list.ui.mono
                            font.pixelSize: 12
                            color: list.ui.text
                        }
                    }
                }
            }
        }
    }

    // Saved wired profiles: only worth showing when there's a choice.
    Repeater {
        model: list.profiles.length > 1 ? list.profiles : []
        Line {
            required property var modelData
            ui: list.ui
            icon: "settings_ethernet"
            title: modelData.id || "Wired profile"
            detail: modelData.isActive ? "In use" : "Saved profile"
            active: !!modelData.isActive
            onClicked: if (!modelData.isActive) NetworkService.connectToSpecificWiredConfig(modelData.uuid)
        }
    }
}
