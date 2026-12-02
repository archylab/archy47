// cpuTemp: the processor's temperature.
import QtQuick
import ".."
import qs.Services

BarMonitor {
    modules: ["cpu"]
    icon: "device_thermostat"
    value: DgopService.cpuTemperature
    warn: 69
    danger: 85
    text: DgopService.cpuTemperature > 0 ? Math.round(DgopService.cpuTemperature) + "°" : "--°"
    reserve: "88°"
    sortKey: "cpu"
}
