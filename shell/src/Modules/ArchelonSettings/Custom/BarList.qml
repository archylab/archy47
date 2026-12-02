// Desktop › Bar: the bars. Pick the one the `bar:` rows below edit (controller.barId), add
// one, rename it, turn it on or off, choose its displays, remove it. row.compact: only the
// chooser. SettingsData.barConfigs through addBarConfig / updateBarConfig / deleteBarConfig.
// Archelon Bar goes on the top or bottom edge, so there are at most two.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Common
import "parts"
import "parts/Memo.js" as Memo

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property bool compact: !!row.compact
    readonly property var bars: (SettingsData.barConfigs || []).filter(b => b && !SettingsData.isDotBarConfig(b))
    readonly property string currentId: {
        const id = controller ? controller.barId : "";
        return bars.some(b => b.id === id) ? id : (bars.length ? bars[0].id : "");
    }
    property string openId: Memo.get("BarList.open", "")
    property bool removeArmed: false

    function nameOf(b) { return b.name || "Bar " + (bars.indexOf(b) + 1); }
    function pick(id) { if (controller) controller.barId = id; }
    function toggleOpen(id) {
        openId = Memo.put("BarList.open", openId === id ? "" : id);
        removeArmed = false;
    }
    function summary(b) {
        if (b.enabled === false)
            return "Off";
        const pos = b.position === 1 ? "Bottom" : "Top";
        const prefs = b.screenPreferences || ["all"];
        const where = prefs.includes("all") ? "all displays"
                    : prefs.length === 1 ? "1 display" : prefs.length + " displays";
        return pos + " · " + where;
    }

    // A new bar is a copy of the first one, on the edge (top or bottom) nothing else holds.
    function addBar() {
        if (SettingsData.edgeBarConfigCount >= 2)
            return;
        const base = SettingsData.getBarConfig("default") || bars[0];
        if (!base)
            return;
        const id = "bar" + Date.now();
        const edge = SettingsData.firstFreeEdge(id, ["all"], [SettingsData.Position.Top, SettingsData.Position.Bottom]);
        const bar = Object.assign(JSON.parse(JSON.stringify(base)), {
            id: id,
            name: "Bar " + (SettingsData.edgeBarConfigCount + 1),
            enabled: true,
            position: edge >= 0 ? edge : (base.position || 0),
            screenPreferences: ["all"],
            showOnLastDisplay: true,
            hideOnLastDisplay: false
        });
        delete bar.island;
        delete bar.dot;
        SettingsData.stripIslandWidget(bar);
        SettingsData.addBarConfig(bar);
        Memo.put("BarList.open", id);
        pick(id);
    }
    function canRemove(b) { return b.id !== "default" && SettingsData.edgeBarConfigCount > 1; }
    function removeBar(b) {
        Memo.put("BarList.open", "");
        pick("");
        SettingsData.deleteBarConfig(b.id);
    }
    function rename(b, text) {
        const name = text.trim();
        if (!name || name === b.name || bars.some(o => o.id !== b.id && o.name === name))
            return;
        SettingsData.updateBarConfig(b.id, { name: name });
    }
    function screenPref(screen) {
        const pref = { name: screen.name, model: screen.model || "" };
        const i = SettingsData.getScreenModelIndex(screen);
        if (i >= 0)
            pref.modelIndex = i;
        return pref;
    }
    function setScreen(b, screen, on) {
        const prefs = (b.screenPreferences || []).filter(p => p !== "all" && !SettingsData.isScreenInPreferences(screen, [p]));
        if (on)
            prefs.push(screenPref(screen));
        if (prefs.length)
            SettingsData.updateBarConfig(b.id, { screenPreferences: prefs });
    }

    // ---- compact: which bar the page edits ---------------------------------------------
    Option {
        visible: list.compact
        ui: list.ui
        first: true
        label: list.bars.length > 1 ? "Editing" : list.bars.length ? list.nameOf(list.bars[0]) : "No bar"
        detail: list.bars.length > 1 ? "" : "The settings below change this bar"
        Segments {
            visible: list.bars.length > 1
            ui: list.ui
            options: list.bars.map(b => [b.id, list.nameOf(b)])
            value: list.currentId
            onChosen: v => list.pick(v)
        }
    }

    // ---- full: every bar ----------------------------------------------------------------
    Repeater {
        model: list.compact ? [] : list.bars
        Column {
            id: entry
            required property var modelData
            required property int index
            readonly property bool open: list.openId === modelData.id
            readonly property bool prefsAll: !Array.isArray(modelData.screenPreferences) || modelData.screenPreferences.includes("all")
            width: list.width

            Line {
                ui: list.ui
                first: entry.index === 0
                icon: "toolbar"
                title: list.nameOf(entry.modelData)
                detail: (entry.modelData.id === list.currentId && list.bars.length > 1 ? "Editing · " : "") + list.summary(entry.modelData)
                active: entry.modelData.id === list.currentId && entry.modelData.enabled !== false
                buttons: [{ icon: entry.open ? "expand_less" : "expand_more", key: "more" }]
                onClicked: { list.pick(entry.modelData.id); list.toggleOpen(entry.modelData.id); }
                onPressed: key => list.toggleOpen(entry.modelData.id)
            }
            Column {
                visible: entry.open
                width: parent.width
                Option {
                    ui: list.ui
                    label: "Show this bar"
                    Toggle {
                        ui: list.ui
                        checked: entry.modelData.enabled !== false
                        onToggled: on => SettingsData.updateBarConfig(entry.modelData.id, { enabled: on })
                    }
                }
                Option {
                    ui: list.ui
                    label: "Name"
                    Field {
                        ui: list.ui
                        width: 200
                        text: entry.modelData.name || ""
                        placeholder: list.nameOf(entry.modelData)
                        commitOnBlur: true
                        onAccepted: t => list.rename(entry.modelData, t)
                    }
                }
                Option {
                    ui: list.ui
                    label: "All displays"
                    Toggle {
                        ui: list.ui
                        checked: entry.prefsAll
                        onToggled: on => SettingsData.updateBarConfig(entry.modelData.id, {
                            screenPreferences: on ? ["all"] : Quickshell.screens.map(s => list.screenPref(s))
                        })
                    }
                }
                Repeater {
                    model: entry.prefsAll ? [] : Quickshell.screens
                    Option {
                        id: scr
                        required property var modelData
                        ui: list.ui
                        indent: 34
                        label: SettingsData.getScreenDisplayName(modelData)
                        detail: modelData.width + " × " + modelData.height
                        Toggle {
                            ui: list.ui
                            checked: SettingsData.isScreenInPreferences(scr.modelData, entry.modelData.screenPreferences || [])
                            onToggled: on => list.setScreen(entry.modelData, scr.modelData, on)
                        }
                    }
                }
                Option {
                    visible: !entry.prefsAll
                    ui: list.ui
                    label: "Show on the only display left"
                    detail: "When the chosen displays are unplugged"
                    Toggle {
                        ui: list.ui
                        checked: entry.modelData.showOnLastDisplay !== false
                        onToggled: on => SettingsData.updateBarConfig(entry.modelData.id, { showOnLastDisplay: on })
                    }
                }
                Option {
                    visible: list.canRemove(entry.modelData)
                    ui: list.ui
                    label: list.removeArmed ? "Press again to remove " + list.nameOf(entry.modelData) : "Remove this bar"
                    Pill {
                        ui: list.ui
                        label: list.removeArmed ? "Remove" : "Remove…"
                        danger: true
                        onClicked: list.removeArmed ? list.removeBar(entry.modelData) : (list.removeArmed = true)
                    }
                }
            }
        }
    }
    Line {
        visible: !list.compact && SettingsData.edgeBarConfigCount < 2
        ui: list.ui
        icon: "add"
        title: "Add a bar"
        detail: "Up to two, top and bottom"
        onClicked: list.addBar()
    }
}
