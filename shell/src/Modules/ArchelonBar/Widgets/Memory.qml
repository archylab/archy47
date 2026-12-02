// memUsage: memory in use, as a percentage or in GB (showInGb), with swap (showSwap).
import QtQuick
import ".."
import qs.Services

BarMonitor {
    id: root
    modules: ["memory"]
    icon: "developer_board"
    value: DgopService.memoryUsage
    warn: 75
    danger: 90
    readonly property bool gb: root.opt("showInGb")
    readonly property bool swap: root.opt("showSwap") && DgopService.totalSwapKB > 0
    readonly property string used: gb ? (DgopService.usedMemoryMB / 1024).toFixed(1) + " GB" : DgopService.memoryUsage.toFixed(0) + "%"
    text: !DgopService.memoryUsage ? "--" : swap ? used + " · " + (DgopService.usedSwapKB / DgopService.totalSwapKB * 100).toFixed(0) + "%" : used
    reserve: gb ? "88.8 GB" : "100%"
    sortKey: "memory"
}
