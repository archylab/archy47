// Archelon Dock: your apps along the bottom of the screen. Pinned ones first, then
// whatever else is open; a click starts an app or brings its window forward (again: its
// next window), the middle button opens another, the right button has Keep in Dock /
// Remove and Close. It is always up on the desktop (Home) and out of the way everywhere
// else: push the pointer against the bottom edge and it slides up over the windows.
// It never takes room from them and has nothing to set. On a floating workspace (Super +
// L, or all of them with Super + Shift + K: user/classic.lua) it stays up, keeps its strip clear of windows
// and holds minimised windows: a ring under an app whose windows are all minimised, and
// a click brings one back. The thinking is in dock.js, the face in ArchelonDockView.qml;
// this fills them from the shell and Hyprland.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import "dock.js" as Dock

Scope {
    id: root

    function entryOf(id) {
        return id ? (DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(Paths.moddedAppId(id))) : null;
    }

    // Does the workspace in front float (Classic) or tile? One word user/classic.lua
    // writes at every config load and workspace change.
    property bool classic: false
    FileView {
        id: modeFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-desktop-mode"
        watchChanges: true
        printErrors: false
        onFileChanged: modeFile.reload()
        onLoaded: root.classic = modeFile.text().trim() === "classic"
        onLoadFailed: root.classic = false
    }

    // Hyprland's side of each window: its address, and whether it sits minimised (on the
    // special:minimized workspace user/classic.lua sends it to).
    function hyprOf(t) {
        if (!CompositorService.isHyprland)
            return null;
        void Hyprland.toplevels?.values;
        return (Hyprland.toplevels?.values ?? []).find(h => h.wayland === t) ?? null;
    }

    // Every open window, with the id its app's pin has (its desktop entry's, when found).
    readonly property var windows: (ToplevelManager.toplevels?.values ?? []).map(t => {
            const h = root.hyprOf(t);
            const ws = h?.workspace?.name ?? h?.lastIpcObject?.workspace?.name ?? "";
            return {
                toplevel: t,
                address: h?.address ?? "",
                app: root.entryOf(t.appId)?.id || t.appId || "",
                focused: t.activated === true,
                minimized: ws === "special:minimized"
            };
        })
    // Saved under "archelon" in the session's dockPins; until the first change, the starters.
    readonly property var pins: {
        void DesktopEntries.applications.values;
        return Dock.pins(SessionData.dockPins?.archelon, id => !!DesktopEntries.byId(id));
    }
    readonly property var row: Dock.items(pins, windows)
    readonly property var faces: row.map(item => {
        const entry = root.entryOf(item.id);
        return {
            id: item.id,
            name: entry?.name || Dock.tidyName(item.id),
            icon: Paths.getAppIcon(item.id, entry),
            pinned: item.pinned,
            count: item.windows.length,
            minimized: item.minimized,
            focused: item.focused,
            first: item.first
        };
    })

    function launch(item) {
        const entry = root.entryOf(item?.id);
        if (entry)
            SessionService.launchDesktopEntry(entry, false);
    }

    // Back from the Dock onto the workspace in front (user/classic.lua decides which).
    function restore(w) {
        if (!w?.address)
            return w?.toplevel?.activate();
        const a = String(w.address).replace(/^0x/, "");
        Quickshell.execDetached(["hyprctl", "eval", `require("user.classic").restore("0x${a}")`]);
    }

    function act(index, button) {
        const item = row[index];
        if (!item)
            return;
        if (button === Qt.MiddleButton)
            return launch(item);
        const what = Dock.click(item, windows);
        if (what.launch)
            launch(item);
        else if (what.restore !== undefined)
            restore(windows[what.restore]);
        else
            windows[what.focus]?.toplevel?.activate();
    }

    function choose(index, action) {
        const item = row[index];
        if (!item)
            return;
        if (action === "new")
            launch(item);
        else if (action === "pin")
            SessionData.setDockPins("archelon", Dock.pin(pins, item.id));
        else if (action === "unpin")
            SessionData.setDockPins("archelon", Dock.unpin(pins, item.id));
        else if (action === "restore")
            item.windows.filter(i => windows[i]?.minimized).forEach(i => restore(windows[i]));
        else if (action === "close")
            item.windows.forEach(i => windows[i]?.toplevel?.close());
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            readonly property var monitor: CompositorService.isHyprland ? Hyprland.monitorFor(modelData) : null
            readonly property bool onDesktop: monitor?.activeWorkspace?.name === "desktop"
            // The pointer is at the edge or on the dock, or was a moment ago.
            property bool held: false
            readonly property bool shown: Dock.revealed({ onDesktop: onDesktop, classic: root.classic, hovered: held })

            visible: root.faces.length > 0
            anchors.bottom: true
            WlrLayershell.namespace: "archelon:dock"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            // Classic: windows keep clear of its strip (a maximised one ends above it).
            exclusionMode: root.classic ? ExclusionMode.Normal : ExclusionMode.Ignore
            exclusiveZone: root.classic ? Dock.reserved(view.m) : 0
            implicitWidth: view.implicitWidth
            implicitHeight: view.implicitHeight
            color: "transparent"
            // Clicks land on the panel (down to the screen's edge) and its menu; hidden, on
            // a thin strip at the edge. Everything else goes to what's underneath.
            mask: Region {
                item: reach
                Region { item: menuReach }
            }

            Item {
                id: reach
                readonly property bool up: win.shown || view.hidden < 1
                x: view.panel.x
                width: view.panel.width
                y: up ? Math.min(view.panel.y, win.height - view.m.edge) : win.height - view.m.edge
                height: win.height - y
            }
            Item {
                id: menuReach
                readonly property bool open: view.menu.visible
                x: view.menu.x
                y: view.menu.y
                width: open ? view.menu.width : 0
                height: open ? view.panel.y - view.menu.y : 0
            }

            HoverHandler {
                id: pointer
                onHoveredChanged: {
                    if (hovered) {
                        leave.stop();
                        if (win.shown)
                            win.held = true;
                        else
                            arrive.restart();
                    } else {
                        arrive.stop();
                        leave.restart();
                    }
                }
            }
            // A pointer that only brushes the edge on its way past doesn't bring it up.
            Timer { id: arrive; interval: 120; onTriggered: win.held = pointer.hovered }
            Timer { id: leave; interval: 350; onTriggered: { win.held = false; view.menuIndex = -1; } }

            ArchelonDockView {
                id: view
                anchors.fill: parent
                ui: ({
                        surface: Theme.surfaceContainer,
                        text: Theme.surfaceText,
                        quiet: Theme.surfaceVariantText,
                        accent: Theme.primary,
                        danger: Theme.error,
                        font: Theme.fontFamily,
                        radius: Theme.cornerRadius
                    })
                items: root.faces
                hidden: win.shown ? 0 : 1
                menuRows: Dock.menu(root.row[menuIndex])
                Behavior on hidden { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                onActivated: (index, button) => {
                    if (button === Qt.RightButton) {
                        menuIndex = menuIndex === index ? -1 : index;
                        return;
                    }
                    menuIndex = -1;
                    root.act(index, button);
                    if (!win.onDesktop)
                        win.held = false;   // done here: out of the way again
                }
                onMenuChosen: (index, action) => {
                    menuIndex = -1;
                    root.choose(index, action);
                }
            }
        }
    }
}
