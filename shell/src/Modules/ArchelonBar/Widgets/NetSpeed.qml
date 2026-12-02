// network_speed_monitor: download and upload speed; hideWhenIdle hides it below 1 KB/s.
import QtQuick
import ".."
import qs.Services
import "../bar.js" as Bar

BarMonitor {
    id: root
    modules: ["network"]
    icon: "swap_vert"
    readonly property bool idle: Math.max(DgopService.networkRxRate, DgopService.networkTxRate) < 1024
    shown: DgopService.dgopAvailable && !(root.opt("hideWhenIdle") && idle)
    text: root.opt("compactMode") ? Bar.rate(DgopService.networkRxRate + DgopService.networkTxRate)
                                  : Bar.rate(DgopService.networkRxRate) + " · " + Bar.rate(DgopService.networkTxRate)
    sortKey: "cpu"
}
