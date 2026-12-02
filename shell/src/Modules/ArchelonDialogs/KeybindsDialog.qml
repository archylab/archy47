// The shortcut cheat sheet (Super + ?): Hyprland's shortcuts as they are now
// (hyprctl binds -j), with their descriptions from binds.lua, searchable. Replaces
// Modals/KeybindsModal; PopoutService.keybindsModal and `archelon-shell ipc call keybinds ...`:
// open(), close(), toggle(), shouldBeVisible.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services
import "views"
import "dialogs.js" as D

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    property var binds: []
    property string query: ""
    property bool all: false

    function open() {
        query = "";
        reader.running = true;
        win.open();
        view.query = "";
        Qt.callLater(view.focusInput);
    }
    function close() { win.close(); }
    function toggle() { win.shown ? close() : open(); }

    Process {
        id: reader
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.binds = JSON.parse(text);
                } catch (e) {
                    root.binds = [];
                }
            }
        }
    }

    DialogWindow {
        id: win
        layer: "archelon:keybinds"
        cardWidth: 620
        onDismissed: root.close()
        KeysView {
            id: view
            ui: win.ui
            focus: true
            icon: "keyboard"
            title: "Shortcuts"
            subtitle: "Super is the Windows key"
            rows: D.bindRows(root.binds, root.query, root.all)
            all: root.all
            onSearched: t => root.query = t
            onAllToggled: on => root.all = on
            onPressed: key => {
                root.close();
                if (key === "settings")
                    Qt.callLater(() => PopoutService.openSettingsWithTab("input"));
            }
        }
    }
}
