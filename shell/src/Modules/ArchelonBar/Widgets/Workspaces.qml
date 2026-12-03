// workspaceSwitcher: Home, then this screen's workspaces (Hyprland, through the shared
// WorkspaceSwitcherModel). Home goes to the desktop workspace and back, as Super + D does
// (config/hypr/user/workspaces.lua); that workspace has no mark of its own. Numbers show
// while Super is held (config/hypr/user/superkeys.lua writes $XDG_RUNTIME_DIR/archelon-super-keys).
// The wheel steps through them, right click opens the overview.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Services
import qs.Widgets
import ".."
import "../bar.js" as Bar

ArchelonBarWidget {
    id: root
    implicitWidth: face.implicitWidth
    shown: model.available

    WorkspaceSwitcherModel {
        id: model
        screenName: root.barScreen?.name ?? ""
        screen: root.barScreen
        followFocus: root.opt("workspaceFollowFocus")
        moveToOutput: root.opt("workspaceMoveToOutput")
        occupiedOnly: root.opt("showOccupiedWorkspacesOnly")
        showSpecial: root.opt("showSpecialWorkspaces")
        reverseScrolling: root.opt("reverseScrolling")
    }

    property bool superNumbers: false
    FileView {
        id: superState
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-super-keys"
        watchChanges: true
        printErrors: false
        onFileChanged: superState.reload()
        onLoaded: {
            const s = superState.text().trim();
            root.superNumbers = s === "n" || s.startsWith("1 ");   // "1 ...": a config from before the ring went
        }
    }

    readonly property var monitor: model.followFocus ? Hyprland.focusedMonitor : Hyprland.monitorFor(root.barScreen)
    readonly property var records: model.workspaceList.map(entry => model.recordOf(entry))

    BarWorkspaces {
        id: face
        ui: root.ui
        home: CompositorService.isHyprland
        homeActive: root.monitor?.activeWorkspace?.name === "desktop"
        items: {
            const ids = root.records.map(ws => ws?.id);
            return model.workspaceList.map((entry, i) => ({
                        label: Bar.workspaceLabel(root.records[i], {
                            showIndex: root.opt("showWorkspaceIndex"),
                            showName: root.opt("showWorkspaceName"),
                            superNumbers: root.superNumbers,
                            ids: ids
                        }),
                        active: model.isActive(entry),
                        occupied: model.isOccupied(entry),
                        urgent: root.records[i]?.urgent === true
                    }));
        }
        onClicked: index => root.jump(index)
        onHomeClicked: root.goHome()
        onSecondary: root.activate(Qt.RightButton)
        onWheel: event => {
            event.accepted = true;
            model.handleWheel(event);
        }
    }

    // A click goes straight there, without the slide (user/workspaces.lua's jump).
    function jump(index) {
        const ws = root.records[index];
        const name = root.barScreen?.name;
        if (!CompositorService.isHyprland || !ws || ws.special || !(ws.id > 0)) {
            model.switchTo(model.workspaceList[index]);
            return;
        }
        if (!model.followFocus && name && name !== Hyprland.focusedMonitor?.name)
            HyprlandService.focusMonitor(name);
        Quickshell.execDetached(["hyprctl", "eval", "require(\"user.workspaces\").jump(" + ws.id + ")"]);
    }

    function goHome() {
        const name = root.barScreen?.name;
        if (!model.followFocus && name && name !== Hyprland.focusedMonitor?.name)
            HyprlandService.focusMonitor(name);
        Quickshell.execDetached(["hyprctl", "eval", "require(\"user.workspaces\").toggle_desktop()"]);
    }

    function activate(button) {
        if (button === Qt.RightButton) {
            const overview = root.bar.hyprlandOverviewLoader?.item;
            if (overview)
                overview.overviewOpen = !overview.overviewOpen;
            return;
        }
        root.goHome();
    }
}
