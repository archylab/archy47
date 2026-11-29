// Predarch desktop widget: battery as a row of pixel cells.
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 300
    property real widgetHeight: 130
    property real defaultWidth: 300
    property real defaultHeight: 130
    property real minWidth: 200
    property real minHeight: 110
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    readonly property real level: BatteryService.batteryLevel
    readonly property int cells: 10
    readonly property int lit: Math.ceil(level / 100 * cells)
    readonly property color cellColor: level <= 15 && !BatteryService.isCharging ? Theme.error : Theme.primary

    PixelPanel {
        title: BatteryService.isCharging ? "Battery · charging" : (BatteryService.isPluggedIn ? "Battery · plugged in" : "Battery")
        icon: BatteryService.isCharging ? "battery_charging_full" : "battery_full"
        transparency: root.cfg.transparency ?? 0.8

        StyledText {
            anchors.centerIn: parent
            visible: !BatteryService.batteryAvailable
            text: "No battery"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
        }

        Column {
            visible: BatteryService.batteryAvailable
            anchors.fill: parent
            spacing: 8

            Row {
                spacing: 10
                StyledText {
                    text: Math.round(root.level) + "%"
                    font.family: Theme.displayFontFamily
                    font.pixelSize: 34
                    color: Theme.surfaceText
                }
                StyledText {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    text: BatteryService.formatTimeRemaining() || ""
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Row {
                id: bar
                width: parent.width
                spacing: 3
                Repeater {
                    model: root.cells
                    delegate: Rectangle {
                        required property int index
                        width: (bar.width - bar.spacing * (root.cells - 1)) / root.cells
                        height: 16
                        radius: 0
                        color: index < root.lit ? root.cellColor : "transparent"
                        border.width: 1
                        border.color: root.cellColor
                    }
                }
            }
        }
    }
}
