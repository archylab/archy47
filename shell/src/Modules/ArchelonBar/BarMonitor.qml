// The shape the system monitors share (Cpu, CpuTemp, Memory, Disk, NetSpeed): an icon and a
// figure from DgopService, the icon warning above `warn` and `danger`; a click opens the
// process list sorted by `sortKey`. Hidden when dgop isn't there.
import QtQuick
import qs.Common
import qs.Services
import "bar.js" as Bar

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: DgopService.dgopAvailable

    property var modules: []
    property string icon: ""
    property real value: 0
    property real warn: Infinity
    property real danger: Infinity
    property string text: ""
    property string reserve: ""
    property string sortKey: "cpu"

    // Polls only while the bar is drawn.
    Ref {
        service: DgopService
        modules: root.modules
        active: root.shown && (root.Window.window?.visible ?? false)
    }

    readonly property string level: Bar.level(value, warn, danger)

    BarCell {
        id: cell
        ui: root.ui
        icon: root.icon
        text: root.text
        reserve: root.opt("minimumWidth") ? root.reserve : ""
        mono: true
        tint: root.level === "danger" ? root.ui.danger : root.level === "warn" ? root.ui.warn : "transparent"
        open: root.openFrom(PopoutService.processListPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        DgopService.setSortBy(root.sortKey);
        root.openPopout({
            loader: PopoutService.processListPopoutLoader,
            triggerSource: root.widgetId
        });
    }
}
