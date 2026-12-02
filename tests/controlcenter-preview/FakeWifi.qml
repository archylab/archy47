// Made-up Wi-Fi list for the preview, drawn with the Settings lines the real one uses.
import QtQuick
import "../../shell/src/Modules/ArchelonSettings/Custom"

Column {
    id: list
    property var ui: null
    width: parent ? parent.width : 400
    Switchline { ui: list.ui; label: "Wi-Fi"; detail: "Connected to Larkspur"; checked: true }
    Repeater {
        model: [
            { ssid: "Larkspur", icon: "signal_wifi_4_bar", detail: "Connected", here: true },
            { ssid: "Larkspur-5G", icon: "network_wifi_3_bar", detail: "Saved" },
            { ssid: "Cafe Nero Guest", icon: "network_wifi_2_bar", detail: "Open" },
            { ssid: "VM8812734", icon: "network_wifi_1_bar", detail: "" }
        ]
        Line {
            required property var modelData
            ui: list.ui
            icon: modelData.icon
            title: modelData.ssid
            detail: modelData.detail
            active: !!modelData.here
            buttons: modelData.here ? [{ label: "Disconnect", key: "d" }, { icon: "delete", key: "f" }] : []
        }
    }
    Line { ui: list.ui; icon: "add"; title: "Join a hidden network…" }
}
