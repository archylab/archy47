// focusedWindow: the focused window's title on this screen, quiet, without the app's name
// on the end (bar.js windowTitle). It takes the room left up to the centre and steps aside
// when there is too little.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services
import ".."
import "../bar.js" as Bar

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    property var window: null
    function update() {
        root.window = CompositorService.activeWindowForScreen(root.barScreen?.name ?? null, root.window, false);
    }
    Component.onCompleted: update()
    readonly property var managerActive: ToplevelManager.activeToplevel
    onManagerActiveChanged: update()
    Connections {
        target: CompositorService
        function onToplevelsChanged() {
            root.update();
        }
    }

    readonly property string appName: window?.appId ? Paths.getAppName(window.appId, DesktopEntries.heuristicLookup(Paths.moddedAppId(window.appId))) : ""
    readonly property bool onThisWorkspace: {
        CompositorService.windowStateRevision;
        return !!window && !!(window.title || window.appId) && CompositorService.windowOnActiveWorkspace(root.barScreen?.name ?? "", window, false);
    }
    // Room up to the centre, less the cell's padding (the left section's slots know it).
    readonly property real room: root.section === "left" ? root.slot.room - 2 * root.ui.m.pad : 400
    shown: onThisWorkspace && cell.text !== "" && room >= 48

    BarCell {
        id: cell
        ui: root.ui
        text: Bar.windowTitle(root.window?.title, root.appName, root.opt("focusedWindowCompactMode"))
        quiet: true
        hoverable: false
        maxTextWidth: Math.max(0, Math.min(400, root.room))
    }
}
