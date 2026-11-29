// Predarch desktop widget: battery charge, a big light figure over a thin meter.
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
    readonly property color fillColor: level <= 15 && !BatteryService.isCharging ? Theme.error : Theme.primary

    PredarchCard {
        title: "Battery"
        detail: BatteryService.isCharging ? "Charging" : (BatteryService.isPluggedIn ? "Plugged in" : (BatteryService.formatTimeRemaining() || ""))
        transparency: root.cfg.transparency ?? 0.72

        StyledText {
            anchors.centerIn: parent
            visible: !BatteryService.batteryAvailable
            text: "No battery"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
        }

        Item {
            visible: BatteryService.batteryAvailable
            anchors.fill: parent

            Row {
                anchors.left: parent.left
                anchors.bottom: meter.top
                anchors.bottomMargin: 12
                spacing: 2
                StyledText {
                    id: figure
                    text: Math.round(root.level)
                    fontToken: "display"
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                    font.letterSpacing: -1
                    font.pixelSize: Math.min(44, Math.max(28, root.height * 0.3))
                    color: Theme.surfaceText
                }
                StyledText {
                    anchors.baseline: figure.baseline
                    text: "%"
                    fontToken: "display"
                    font.weight: Font.Light
                    font.pixelSize: figure.font.pixelSize * 0.5
                    color: Theme.withAlpha(Theme.surfaceText, 0.45)
                }
            }

            PredarchMeter {
                id: meter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 6
                value: root.level / 100
                fillColor: root.fillColor
            }
        }
    }
}
