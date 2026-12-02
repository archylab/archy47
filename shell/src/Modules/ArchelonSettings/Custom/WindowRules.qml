// Desktop › Window rules: how particular windows open (floating, maximised, on a workspace,
// see-through...). Click a rule to change it; "Add a rule" can start from a window that's
// open now. Kept by WindowRulesService (list/add/update/remove/reorder) in
// ~/.config/hypr/dms/windowrules.lua, then CompositorService.reloadAfterWindowRuleWrite().
// The editor owns the common fields; anything else a rule has is kept as it was.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland
import qs.Common
import qs.Services
import "parts"
import "parts/Memo.js" as Memo

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property var rules: Memo.get("WindowRules.rules", [])
    property bool loaded: Memo.get("WindowRules.loaded", false)
    property string openId: Memo.get("WindowRules.open", "")       // a rule id, or "new"
    property var draft: Memo.get("WindowRules.draft", null)
    property string armed: ""
    property bool busy: false
    property string error: ""

    // What the editor changes; the rest of a rule is carried through untouched.
    readonly property var ownedActions: ["openFloating", "openMaximized", "openFullscreen", "pin", "opacity", "workspace", "monitor"]
    readonly property var windows: {
        const seen = {};
        const out = [];
        for (const t of (ToplevelManager.toplevels ? ToplevelManager.toplevels.values : [])) {
            const id = t.appId || "";
            if (id && !seen[id] && !id.startsWith("org.quickshell")) {
                seen[id] = true;
                out.push({ appId: id, title: t.title || "" });
            }
        }
        return out;
    }

    Component.onCompleted: load()

    function load() {
        WindowRulesService.list((error, all) => {
            if (error) {
                list.error = "Couldn't read the rules: " + error;
                return;
            }
            // Rules the shell keeps for its own windows stay out of the list.
            list.rules = Memo.put("WindowRules.rules", all.filter(r => !String(r.id || "").startsWith("dms-")));
            list.loaded = Memo.put("WindowRules.loaded", true);
            list.error = "";
        });
    }
    function after(error) {
        list.busy = false;
        if (error) {
            list.error = "That didn't work: " + error;
            return;
        }
        CompositorService.reloadAfterWindowRuleWrite();
        list.load();
    }
    // argv: [op, ...args] with op one of add (rule), update (id, rule), remove (id), reorder (ids)
    function run(argv) {
        busy = true;
        const done = error => list.after(error);
        switch (argv[0]) {
        case "add":
            WindowRulesService.add(argv[1], done);
            break;
        case "update":
            WindowRulesService.update(argv[1], argv[2], done);
            break;
        case "remove":
            WindowRulesService.remove(argv[1], done);
            break;
        case "reorder":
            WindowRulesService.reorder(argv[1], done);
            break;
        }
    }

    function summary(r) {
        const m = r.matchCriteria || {};
        const a = r.actions || {};
        const does = [];
        if (a.openFloating) does.push("floats");
        if (a.openMaximized) does.push("maximised");
        if (a.openFullscreen) does.push("fullscreen");
        if (a.pin) does.push("on every workspace");
        if (a.opacity !== undefined && a.opacity !== null && a.opacity !== "") does.push(Math.round(a.opacity * 100) + "% opaque");
        if (a.workspace) does.push("workspace " + a.workspace);
        if (a.monitor) does.push("on " + a.monitor);
        const other = Object.keys(a).filter(k => !ownedActions.includes(k) && a[k] !== undefined && a[k] !== null && a[k] !== "").length;
        if (other) does.push(other + " more");
        const who = m.appId || m.title || "Any window";
        return (r.enabled === false ? "Off · " : "") + who + (does.length ? " · " + does.join(", ") : "");
    }
    function edit(rule) {
        armed = "";
        if (openId === (rule ? rule.id : "new")) {
            openId = Memo.put("WindowRules.open", "");
            return;
        }
        const m = rule ? (rule.matchCriteria || {}) : {};
        const a = rule ? (rule.actions || {}) : {};
        setDraft({
            name: rule ? (rule.name || "") : "",
            appId: m.appId || "",
            title: m.title || "",
            enabled: rule ? rule.enabled !== false : true,
            openFloating: !!a.openFloating,
            openMaximized: !!a.openMaximized,
            openFullscreen: !!a.openFullscreen,
            pin: !!a.pin,
            opacity: a.opacity !== undefined && a.opacity !== null && a.opacity !== "" ? Math.round(Number(a.opacity) * 100) : -1,
            workspace: a.workspace ? String(a.workspace) : "",
            monitor: a.monitor ? String(a.monitor) : ""
        });
        openId = Memo.put("WindowRules.open", rule ? rule.id : "new");
    }
    function setDraft(d) { draft = Memo.put("WindowRules.draft", d); }
    function change(key, value) {
        const d = Object.assign({}, draft || {});
        d[key] = value;
        setDraft(d);
    }
    function save(rule) {
        const d = draft || {};
        const match = Object.assign({}, rule ? (rule.matchCriteria || {}) : {});
        delete match.appId;
        delete match.title;
        if (d.appId.trim()) match.appId = d.appId.trim();
        if (d.title.trim()) match.title = d.title.trim();
        const actions = Object.assign({}, rule ? (rule.actions || {}) : {});
        for (const k of ownedActions)
            delete actions[k];
        for (const k of ["openFloating", "openMaximized", "openFullscreen", "pin"])
            if (d[k]) actions[k] = true;
        if (d.opacity >= 0) actions.opacity = d.opacity / 100;
        if (d.workspace.trim()) actions.workspace = d.workspace.trim();
        if (d.monitor.trim()) actions.monitor = d.monitor.trim();
        const data = {
            name: d.name.trim() || match.appId || match.title || "Rule",
            matchCriteria: match,
            actions: actions,
            enabled: d.enabled !== false
        };
        if (rule && (rule.excludes || []).length)
            data.excludes = rule.excludes;
        openId = Memo.put("WindowRules.open", "");
        run(rule ? ["update", rule.id, data] : ["add", data]);
    }
    function reorder(index, delta) {
        const to = index + delta;
        if (to < 0 || to >= rules.length)
            return;
        const ids = rules.map(r => r.id);
        const id = ids.splice(index, 1)[0];
        ids.splice(to, 0, id);
        run(["reorder", ids]);
    }

    Repeater {
        model: list.rules
        Column {
            id: rl
            required property var modelData
            required property int index
            width: list.width
            Line {
                ui: list.ui
                first: rl.index === 0
                icon: "select_window"
                title: rl.modelData.name || "Rule"
                detail: list.summary(rl.modelData)
                active: rl.modelData.enabled !== false
                buttons: list.rules.length > 1 ? [{ icon: "arrow_upward", key: "up" }, { icon: "arrow_downward", key: "down" }] : []
                onClicked: list.edit(rl.modelData)
                onPressed: k => list.reorder(rl.index, k === "up" ? -1 : 1)
            }
            Loader {
                active: list.openId === rl.modelData.id
                width: parent.width
                sourceComponent: editor
                onLoaded: item.rule = rl.modelData
            }
        }
    }
    Note {
        visible: list.loaded && list.rules.length === 0 && list.openId !== "new"
        ui: list.ui
        text: "No rules yet. Rules in ~/.config/hypr/user/rules.lua apply too."
    }
    Note {
        visible: !!list.error
        ui: list.ui
        color: "#ef4444"
        text: list.error
    }
    Line {
        ui: list.ui
        icon: "add"
        title: "Add a rule"
        busy: list.busy
        onClicked: list.edit(null)
    }
    Loader {
        active: list.openId === "new"
        width: list.width
        sourceComponent: editor
    }

    // ---- the editor, under the rule it edits (or under "Add a rule") -------------------
    Component {
        id: editor
        Column {
            id: ed
            property var rule: null
            readonly property var d: list.draft || {}
            width: parent ? parent.width : list.width

            Option {
                ui: list.ui
                indent: 54
                label: "Name"
                Field {
                    ui: list.ui; width: 220
                    text: ed.d.name || ""
                    placeholder: "Optional"
                    commitOnBlur: true
                    onEdited: t => list.change("name", t)
                }
            }
            Option {
                ui: list.ui
                indent: 54
                label: "App"
                detail: "Its app id (a regular expression)"
                Field {
                    ui: list.ui; width: 220; mono: true
                    text: ed.d.appId || ""
                    placeholder: "e.g. ^(firefox)$"
                    commitOnBlur: true
                    onEdited: t => list.change("appId", t)
                }
            }
            // Open windows, to fill the app in with one click.
            Flow {
                visible: !ed.rule && list.windows.length > 0
                x: 54
                width: parent.width - 72
                spacing: 6
                bottomPadding: 8
                Repeater {
                    model: list.windows
                    Pill {
                        required property var modelData
                        ui: list.ui
                        label: modelData.appId
                        onClicked: list.change("appId", "^(" + modelData.appId.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + ")$")
                    }
                }
            }
            Option {
                ui: list.ui
                indent: 54
                label: "Window title"
                detail: "Optional; a regular expression"
                Field {
                    ui: list.ui; width: 220; mono: true
                    text: ed.d.title || ""
                    commitOnBlur: true
                    onEdited: t => list.change("title", t)
                }
            }
            Repeater {
                model: [["openFloating", "Float"], ["openMaximized", "Open maximised"], ["openFullscreen", "Open fullscreen"],
                        ["pin", "Show on every workspace", "Floating windows only"]]
                Option {
                    id: flag
                    required property var modelData
                    ui: list.ui
                    indent: 54
                    label: modelData[1]
                    detail: modelData[2] || ""
                    Toggle {
                        ui: list.ui
                        checked: !!ed.d[flag.modelData[0]]
                        onToggled: on => list.change(flag.modelData[0], on)
                    }
                }
            }
            Option {
                ui: list.ui
                indent: 54
                label: "See-through"
                Row {
                    spacing: 10
                    Stepper {
                        visible: ed.d.opacity >= 0
                        ui: list.ui
                        value: ed.d.opacity >= 0 ? ed.d.opacity : 100
                        min: 10; max: 100; step: 5
                        format: v => v + "%"
                        onChanged: v => list.change("opacity", v)
                    }
                    Toggle {
                        anchors.verticalCenter: parent.verticalCenter
                        ui: list.ui
                        checked: ed.d.opacity >= 0
                        onToggled: on => list.change("opacity", on ? 90 : -1)
                    }
                }
            }
            Option {
                ui: list.ui
                indent: 54
                label: "Workspace"
                detail: "A number or name; empty: where you are"
                Field {
                    ui: list.ui; width: 120
                    text: ed.d.workspace || ""
                    commitOnBlur: true
                    onEdited: t => list.change("workspace", t)
                }
            }
            Option {
                ui: list.ui
                indent: 54
                label: "Display"
                detail: "Its name, e.g. eDP-1; empty: any"
                Field {
                    ui: list.ui; width: 120
                    text: ed.d.monitor || ""
                    commitOnBlur: true
                    onEdited: t => list.change("monitor", t)
                }
            }
            Option {
                visible: !!ed.rule
                ui: list.ui
                indent: 54
                label: "Rule is on"
                Toggle {
                    ui: list.ui
                    checked: ed.d.enabled !== false
                    onToggled: on => list.change("enabled", on)
                }
            }
            Option {
                ui: list.ui
                indent: 54
                label: ed.rule && list.armed === ed.rule.id ? "Press again to remove the rule" : ""
                Row {
                    spacing: 6
                    Pill {
                        visible: !!ed.rule
                        ui: list.ui
                        label: "Remove"
                        danger: true
                        onClicked: {
                            if (list.armed !== ed.rule.id)
                                return list.armed = ed.rule.id;
                            Memo.put("WindowRules.open", "");
                            list.openId = "";
                            list.run(["remove", ed.rule.id]);
                        }
                    }
                    Pill {
                        ui: list.ui
                        label: "Cancel"
                        onClicked: list.openId = Memo.put("WindowRules.open", "")
                    }
                    Pill {
                        ui: list.ui
                        label: ed.rule ? "Save" : "Add"
                        primary: true
                        enabled: !!((ed.d.appId || "").trim() || (ed.d.title || "").trim()) && !list.busy
                        onClicked: list.save(ed.rule)
                    }
                }
            }
        }
    }
}
