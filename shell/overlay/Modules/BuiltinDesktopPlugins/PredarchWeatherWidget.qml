// Predarch desktop widget: current weather, a big light temperature.
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 300
    property real widgetHeight: 170
    property real defaultWidth: 300
    property real defaultHeight: 170
    property real minWidth: 220
    property real minHeight: 140
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    readonly property var w: WeatherService.weather
    Component.onCompleted: WeatherService.addRef()
    Component.onDestruction: WeatherService.removeRef()

    PredarchCard {
        title: root.w.city || "Weather"
        detail: root.w.available ? WeatherService.getWeatherCondition(root.w.wCode) : ""
        transparency: root.cfg.transparency ?? 0.72

        StyledText {
            anchors.centerIn: parent
            visible: !root.w.available
            text: root.w.loading ? "Loading weather…" : "Weather unavailable"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
        }

        Item {
            visible: root.w.available
            anchors.fill: parent

            StyledText {
                id: temp
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -10
                text: WeatherService.formatTemp(root.w.temp)
                fontToken: "display"
                font.weight: Font.Light
                font.letterSpacing: -1
                font.pixelSize: Math.min(root.height * 0.32, 56)
                color: Theme.surfaceText
            }
            DIcon {
                anchors.right: parent.right
                anchors.verticalCenter: temp.verticalCenter
                name: WeatherService.getWeatherIcon(root.w.wCode, root.w.isDay)
                size: temp.font.pixelSize
                color: Theme.primary
            }
            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                text: "Feels like " + WeatherService.formatTemp(root.w.feelsLike) + "   ·   " + root.w.humidity + "% humidity"
                color: Theme.withAlpha(Theme.surfaceText, 0.5)
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.NoWrap
            }
        }
    }
}
