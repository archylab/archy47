// cpuUsage: how busy the processor is.
import QtQuick
import ".."
import qs.Services

BarMonitor {
    modules: ["cpu"]
    icon: "memory"
    value: DgopService.cpuUsage
    warn: 60
    danger: 80
    text: DgopService.cpuUsage ? DgopService.cpuUsage.toFixed(0) + "%" : "--%"
    reserve: "100%"
    sortKey: "cpu"
}
