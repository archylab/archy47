// diskUsage: how full a disk is (mountPath, / by default).
import QtQuick
import ".."
import qs.Services

BarMonitor {
    id: root
    modules: ["diskmounts"]
    icon: "storage"
    readonly property var mount: {
        const mounts = DgopService.diskMounts || [];
        const wanted = root.opt("mountPath") || "/";
        return mounts.find(m => m.mount === wanted) ?? mounts.find(m => m.mount === "/") ?? mounts[0] ?? null;
    }
    value: parseFloat(String(mount?.percent ?? "").replace("%", "")) || 0
    warn: 85
    danger: 95
    text: value ? value.toFixed(0) + "%" : "--%"
    reserve: "100%"
    sortKey: "memory"
}
