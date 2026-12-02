// Bluetooth: the switch, your devices (click to connect or disconnect), and devices
// nearby while it looks (click to pair). BluetoothService (BlueZ, through Quickshell).
import QtQuick
import qs.Services

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400
    readonly property var adapter: BluetoothService.adapter
    readonly property var all: BluetoothService.devices ? BluetoothService.sortDevices(BluetoothService.devices.values.filter(d => BluetoothService.hasRealName(d))) : []
    readonly property var paired: all.filter(d => d.paired || d.trusted)
    readonly property var nearby: all.filter(d => !d.paired && !d.trusted)

    Component.onDestruction: if (adapter && adapter.discovering) adapter.discovering = false

    Switchline {
        ui: list.ui
        label: "Bluetooth"
        detail: !BluetoothService.available ? "No Bluetooth on this computer" : !BluetoothService.enabled ? "Off"
              : list.adapter && list.adapter.discovering ? "Looking for devices…" : "On"
        checked: BluetoothService.enabled
        onToggled: on => BluetoothService.setBluetoothEnabled(on)
    }
    Repeater {
        model: BluetoothService.enabled ? list.paired : []
        Line {
            required property var modelData
            ui: list.ui
            icon: BluetoothService.getDeviceIcon(modelData)
            title: modelData.name
            detail: [modelData.connected ? "Connected" : BluetoothService.isDeviceBusy(modelData) ? "Connecting…" : "Not connected",
                     modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "% battery" : ""].filter(x => x).join(" · ")
            active: modelData.connected
            busy: BluetoothService.isDeviceBusy(modelData)
            first: false
            buttons: [{ icon: "delete", key: "forget" }]
            onClicked: modelData.connected ? modelData.disconnect() : BluetoothService.connectDeviceWithTrust(modelData)
            onPressed: key => { if (key === "forget") modelData.forget(); }
        }
    }
    Line {
        visible: BluetoothService.enabled && !!list.adapter
        ui: list.ui
        icon: list.adapter && list.adapter.discovering ? "bluetooth_searching" : "add"
        title: list.adapter && list.adapter.discovering ? "Stop looking" : "Add a device"
        detail: list.adapter && list.adapter.discovering ? "Put the device in pairing mode; it shows up below" : ""
        busy: list.adapter && list.adapter.discovering
        onClicked: list.adapter.discovering = !list.adapter.discovering
    }
    Repeater {
        model: BluetoothService.enabled && list.adapter && list.adapter.discovering ? list.nearby : []
        Line {
            required property var modelData
            ui: list.ui
            icon: BluetoothService.getDeviceIcon(modelData)
            title: modelData.name
            detail: modelData.pairing ? "Pairing…" : "Click to pair"
            busy: !!modelData.pairing
            onClicked: BluetoothService.pairDevice(modelData, () => {})
        }
    }
}
