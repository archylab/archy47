// Predarch desktop widget: current weather, big pixel temperature.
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

    PixelPanel {
        title: root.w.city || "Weather"
        icon: "partly_cloudy_day"
        transparency: root.cfg.transparency ?? 0.8

        StyledText {
            anchors.centerIn: parent
            visible: !root.w.available
            text: root.w.loading ? "Loading weather…" : "Weather unavailable"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
        }

        Row {
            visible: root.w.available
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            DIcon {
                name: WeatherService.getWeatherIcon(root.w.wCode, root.w.isDay)
                size: Math.min(root.height * 0.38, 64)
                color: Theme.primary
                anchors.verticalCenter: parent.verticalCenter
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                StyledText {
                    text: WeatherService.formatTemp(root.w.temp)
                    font.family: Theme.displayFontFamily
                    font.pixelSize: Math.min(root.height * 0.3, 52)
                    color: Theme.surfaceText
                }
                StyledText {
                    text: WeatherService.getWeatherCondition(root.w.wCode)
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeMedium
                }
                StyledText {
                    text: "Feels " + WeatherService.formatTemp(root.w.feelsLike) + " · " + root.w.humidity + "% · " + root.w.wind
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }
}
