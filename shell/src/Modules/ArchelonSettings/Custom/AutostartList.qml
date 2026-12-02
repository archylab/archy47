// Apps › Start at login: the apps and commands in ~/.config/autostart (click one to turn it
// on or off; the bin removes it), then adding an app or a command. Turning one off writes
// Hidden=true into its file, as the XDG autostart spec has it.
// AppSearchService.getVisibleApplications for the apps; DesktopService.ensureProbed /
// isSystemd / systemdAutostartTargetActive to warn when nothing in this session starts
// ~/.config/autostart (xdg-desktop-autostart.target inactive).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/autostart"
    property var entries: []
    property string adding: ""         // "", "app" or "command"
    property string query: ""
    readonly property bool notRunning: DesktopService.isSystemd && DesktopService.systemdAutostartTargetChecked && !DesktopService.systemdAutostartTargetActive

    Component.onCompleted: { DesktopService.ensureProbed(); refresh(); }

    function refresh() { reader.running = true; }
    Process {
        id: reader
        command: ["sh", "-c", 'for f in "$1"/*.desktop; do [ -f "$f" ] && { printf "\\n@@FILE %s\\n" "$f"; cat "$f"; }; done; true', "sh", list.dir]
        stdout: StdioCollector { onStreamFinished: list.entries = list.parse(text) }
    }
    function parse(text) {
        const out = [];
        for (const chunk of text.split("\n@@FILE ").slice(1)) {
            const nl = chunk.indexOf("\n");
            const path = chunk.slice(0, nl);
            const body = chunk.slice(nl + 1);
            let inEntry = false, name = "", exec = "", hidden = false;
            for (const raw of body.split("\n")) {
                const line = raw.trim();
                if (line.startsWith("[")) { if (inEntry) break; inEntry = line === "[Desktop Entry]"; continue; }
                if (!inEntry) continue;
                let m;
                if ((m = /^Name=(.+)$/.exec(line))) name = m[1];
                else if ((m = /^Exec=(.+)$/.exec(line))) exec = m[1];
                else if ((m = /^Hidden=(true|false)$/.exec(line))) hidden = m[1] === "true";
            }
            if (name && exec)
                out.push({ path: path, name: name, exec: exec, hidden: hidden, content: body });
        }
        return out.sort((a, b) => a.name.localeCompare(b.name));
    }

    // Changes: one small process each, then read the folder again.
    Component {
        id: job
        Process {
            onExited: { list.refresh(); destroy(); }
        }
    }
    function run(argv) { job.createObject(list, { command: argv, running: true }); }
    function write(path, content) {
        run(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s" "$2" > "$1"', "sh", path, content]);
    }
    function fileName(name) {
        let base = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "entry";
        let candidate = base, n = 2;
        while (entries.some(e => e.path === dir + "/" + candidate + ".desktop"))
            candidate = base + "-" + n++;
        return dir + "/" + candidate + ".desktop";
    }
    function addEntry(name, exec, icon) {
        write(fileName(name), "[Desktop Entry]\nType=Application\nName=" + name + "\nExec=" + exec + "\n" + (icon ? "Icon=" + icon + "\n" : ""));
        adding = "";
        query = "";
    }
    function setHidden(e, hidden) {
        const lines = e.content.split("\n");
        let found = false;
        const merged = lines.map(l => {
            if (!/^Hidden=(true|false)\s*$/.test(l))
                return l;
            found = true;
            return "Hidden=" + hidden;
        });
        if (!found) {
            const i = merged.findIndex(l => l.trim() === "[Desktop Entry]");
            merged.splice(i >= 0 ? i + 1 : 0, 0, "Hidden=" + hidden);
        }
        write(e.path, merged.join("\n"));
    }
    readonly property var apps: adding === "app" ? (AppSearchService.getVisibleApplications() || []) : []
    readonly property var matches: {
        const q = query.trim().toLowerCase();
        return apps.filter(a => a.name && (!q || a.name.toLowerCase().includes(q)))
                   .sort((a, b) => a.name.localeCompare(b.name)).slice(0, 8);
    }

    Note {
        visible: list.notRunning
        ui: list.ui
        color: "#f59e0b"
        text: "Nothing in this session starts these at login yet (xdg-desktop-autostart.target isn't active)."
    }
    Repeater {
        model: list.entries
        Line {
            required property var modelData
            required property int index
            ui: list.ui
            first: index === 0 && !list.notRunning
            icon: modelData.hidden ? "radio_button_unchecked" : "check_circle"
            title: modelData.name
            detail: modelData.hidden ? "Off" : modelData.exec
            active: !modelData.hidden
            buttons: [{ icon: "delete", key: "remove" }]
            onClicked: list.setHidden(modelData, !modelData.hidden)
            onPressed: list.run(["rm", "-f", modelData.path])
        }
    }
    Line {
        visible: list.entries.length === 0
        ui: list.ui
        first: !list.notRunning
        icon: "info"
        title: "Nothing starts at login"
    }

    Line {
        ui: list.ui
        icon: list.adding === "app" ? "expand_less" : "add"
        title: "Add an app"
        onClicked: { list.adding = list.adding === "app" ? "" : "app"; if (list.adding) Qt.callLater(() => search.takeFocus()); }
    }
    Item {
        visible: list.adding === "app"
        width: list.width
        height: 48
        Field {
            id: search
            x: 54
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(320, parent.width - 72)
            ui: list.ui
            placeholder: "Search apps"
            onEdited: t => list.query = t
            onAccepted: if (list.matches.length) list.addEntry(list.matches[0].name, list.matches[0].execString || list.matches[0].exec || "", list.matches[0].icon || "")
        }
    }
    Repeater {
        model: list.matches
        Line {
            required property var modelData
            ui: list.ui
            icon: "apps"
            title: modelData.name
            detail: modelData.comment || ""
            buttons: [{ label: "Add", key: "add" }]
            onClicked: list.addEntry(modelData.name, modelData.execString || modelData.exec || "", modelData.icon || "")
            onPressed: list.addEntry(modelData.name, modelData.execString || modelData.exec || "", modelData.icon || "")
        }
    }

    Line {
        ui: list.ui
        icon: list.adding === "command" ? "expand_less" : "terminal"
        title: "Add a command"
        onClicked: list.adding = list.adding === "command" ? "" : "command"
    }
    Option {
        visible: list.adding === "command"
        ui: list.ui; indent: 54; label: "Name"
        Field { id: cmdName; ui: list.ui; width: 260; placeholder: "e.g. Sync notes" }
    }
    Option {
        visible: list.adding === "command"
        ui: list.ui; indent: 54; label: "Command"
        Field { id: cmdExec; ui: list.ui; width: 260; mono: true; placeholder: "e.g. syncthing --no-browser" }
    }
    Item {
        visible: list.adding === "command"
        width: list.width
        height: 50
        Pill {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            ui: list.ui
            primary: true
            label: "Add"
            enabled: cmdName.text.trim() !== "" && cmdExec.text.trim() !== ""
            onClicked: { list.addEntry(cmdName.text.trim(), cmdExec.text.trim(), ""); cmdName.text = ""; cmdExec.text = ""; }
        }
    }
}
