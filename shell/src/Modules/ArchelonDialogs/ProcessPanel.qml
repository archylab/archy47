// The process monitor's workings, shared by its window (ProcessMonitor) and the bar's
// popout (ProcessPopout): DgopService's processes (its own /proc reader samples them while
// `active`), sorted and searched here, and ending one (kill; pkexec for another user's).
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "views"
import "dialogs.js" as D

ProcessView {
    id: panel
    property bool active: false
    property string queryText: ""
    property var pending: ({})          // pid -> when it was asked to end

    icon: "monitoring"
    title: "Processes"
    subtitle: DgopService.allProcesses.length ? DgopService.allProcesses.length + " running" : (DgopService.dgopAvailable ? "Reading…" : "Can't read the processes")
    sort: DgopService.currentSort === "memory" || DgopService.currentSort === "name" ? DgopService.currentSort : "cpu"
    buttons: []

    readonly property var shownProcesses: D.processRows(DgopService.allProcesses, sort, queryText, 200)
    rows: shownProcesses.map(p => ({
        pid: p.pid,
        name: p.command || ("pid " + p.pid),
        detail: p.pid + (p.username ? " · " + p.username : "") + (p.fullCommand && p.fullCommand !== p.command ? " · " + p.fullCommand : ""),
        cpu: (p.cpu || 0).toFixed(1) + " %",
        mem: D.memoryText(p.memoryKB),
        hot: (p.cpu || 0) >= 50
    }))
    stats: DgopService.totalMemoryKB <= 0 ? [] : [
        { label: "CPU", value: Math.round(DgopService.cpuUsage) + " %", fraction: DgopService.cpuUsage / 100 },
        { label: "Memory", value: D.memoryText(DgopService.usedMemoryKB) + " of " + D.memoryText(DgopService.totalMemoryKB),
          fraction: DgopService.totalMemoryKB ? DgopService.usedMemoryKB / DgopService.totalMemoryKB : 0 }
    ]

    onSearched: t => queryText = t
    onSorted: k => DgopService.setSortBy(k)
    onSelectPid: pid => { selectedPid = pid; if (armedPid !== pid) armedPid = -1; }
    onEndPid: pid => end(pid)
    onActiveChanged: if (active) { queryText = ""; query = ""; selectedPid = -1; armedPid = -1; }

    Ref {
        service: DgopService
        modules: ["processes", "cpu", "memory", "system"]
        active: panel.active
    }
    // All processes, not only the top ones, so a search finds idle ones too.
    property bool _full: false
    Component.onCompleted: syncFull()
    Component.onDestruction: if (_full) DgopService.releaseFullProcessList()
    function syncFull() {
        const want = active;
        if (want === _full)
            return;
        _full = want;
        if (want)
            DgopService.requestFullProcessList();
        else
            DgopService.releaseFullProcessList();
    }
    Connections {
        target: panel
        function onActiveChanged() { panel.syncFull(); }
    }

    function end(pid) {
        const p = DgopService.allProcesses.find(x => x.pid === pid);
        if (!p)
            return;
        const force = armedPid === pid;
        const mine = !p.username || p.username === UserInfoService.username;
        const argv = (mine ? [] : ["pkexec"]).concat(force ? ["kill", "-KILL", String(pid)] : ["kill", String(pid)]);
        Quickshell.execDetached(argv);
        ToastService.showInfo((force ? "Forced " : "Asked ") + (p.command || pid) + (force ? " to quit" : " to end"));
        armedPid = pid;           // still there next time: the button forces it
        selectedPid = pid;
    }
}
