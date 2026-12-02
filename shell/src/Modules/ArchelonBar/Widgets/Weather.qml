// weather: the sky and the temperature; a click opens the dashboard's weather tab.
import QtQuick
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: SettingsData.weatherEnabled && WeatherService.weather.available

    Component.onCompleted: WeatherService.addRef()
    Component.onDestruction: WeatherService.removeRef()

    BarCell {
        id: cell
        ui: root.ui
        icon: WeatherService.getWeatherIcon(WeatherService.weather.wCode)
        text: WeatherService.currentTempText(false)
        mono: true
        open: root.openFrom(PopoutService.dankDashPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        root.openPopout({
            loader: PopoutService.dankDashPopoutLoader,
            triggerSource: root.bar.barId + "-" + root.section + "-weather",
            screenTrigger: true,
            prepare: popout => popout.requestTab("weather")
        });
    }
}
