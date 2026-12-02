// Keyboard & Mouse › Keyboard: the keyboard layouts (the first is the one you start with),
// each with its variant, and the keys that switch between them. Names come from xkb's
// /usr/share/X11/xkb/rules/base.lst. Writes SettingsData.keyboardLayouts and
// keyboardVariants (comma lists, side by side) and the grp: part of keyboardOptions,
// keeping its other options.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.Common
import "parts"
import "parts/Memo.js" as Memo

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property var names: Memo.get("KeyboardLayouts.names", ({}))      // "us" -> "English (US)"
    property var variants: Memo.get("KeyboardLayouts.variants", ({}))  // "de" -> [["nodeadkeys", "German (no dead keys)"], ...]
    property string openKey: Memo.get("KeyboardLayouts.open", "")
    property string query: ""

    readonly property var layouts: String(SettingsData.keyboardLayouts || "").split(",").map(s => s.trim()).filter(s => s)
    readonly property var layoutVariants: {
        const v = String(SettingsData.keyboardVariants || "").split(",").map(s => s.trim());
        return layouts.map((l, i) => v[i] || "");
    }
    readonly property string switchKeys: {
        const grp = String(SettingsData.keyboardOptions || "").split(",").find(o => o.trim().startsWith("grp:")) || "";
        return grp.trim();
    }
    readonly property var switchOptions: [["", "None"], ["grp:alt_shift_toggle", "Alt + Shift"],
                                          ["grp:shifts_toggle", "Both Shifts"], ["grp:caps_toggle", "Caps Lock"]]
    readonly property var matches: {
        const q = query.trim().toLowerCase();
        if (!q)
            return [];
        const out = [];
        for (const code in names) {
            if (layouts.includes(code))
                continue;
            if (code.toLowerCase().startsWith(q) || names[code].toLowerCase().includes(q))
                out.push([code, names[code]]);
        }
        return out.sort((a, b) => a[1].localeCompare(b[1])).slice(0, 8);
    }

    function nameOf(code) { return names[code] || code; }
    function variantName(code, v) {
        const found = (variants[code] || []).find(x => x[0] === v);
        return found ? found[1] : v;
    }
    function write(layouts, variants) {
        SettingsData.set("keyboardLayouts", layouts.join(","));
        // Trailing empty variants are left off, as people write them by hand.
        const v = variants.slice();
        while (v.length && !v[v.length - 1])
            v.pop();
        SettingsData.set("keyboardVariants", v.join(","));
    }
    function addLayout(code) {
        write(layouts.concat([code]), layoutVariants.concat([""]));
        query = "";
        openKey = Memo.put("KeyboardLayouts.open", "");
    }
    function removeLayout(i) {
        const l = layouts.slice(), v = layoutVariants.slice();
        l.splice(i, 1);
        v.splice(i, 1);
        openKey = Memo.put("KeyboardLayouts.open", "");
        write(l, v);
    }
    function makeFirst(i) {
        const l = layouts.slice(), v = layoutVariants.slice();
        l.unshift(l.splice(i, 1)[0]);
        v.unshift(v.splice(i, 1)[0]);
        openKey = Memo.put("KeyboardLayouts.open", "");
        write(l, v);
    }
    function setVariant(i, variant) {
        const v = layoutVariants.slice();
        v[i] = variant;
        write(layouts, v);
    }
    function setSwitch(grp) {
        const opts = String(SettingsData.keyboardOptions || "").split(",").map(o => o.trim()).filter(o => o && !o.startsWith("grp:"));
        if (grp)
            opts.push(grp);
        SettingsData.set("keyboardOptions", opts.join(","));
    }

    // xkb's list of layouts and variants, read once.
    FileView {
        path: Object.keys(list.names).length ? "" : "/usr/share/X11/xkb/rules/base.lst"
        printErrors: false
        onLoaded: {
            const names = {}, variants = {};
            let part = "";
            for (const line of text().split("\n")) {
                if (line.startsWith("! ")) {
                    part = line.slice(2).trim();
                    continue;
                }
                const m = /^\s+(\S+)\s+(.*)$/.exec(line);
                if (!m)
                    continue;
                if (part === "layout") {
                    names[m[1]] = m[2].trim();
                } else if (part === "variant") {
                    const v = /^(\S+):\s*(.*)$/.exec(m[2].trim());
                    if (v)
                        (variants[v[1]] = variants[v[1]] || []).push([m[1], v[2]]);
                }
            }
            list.variants = Memo.put("KeyboardLayouts.variants", variants);
            list.names = Memo.put("KeyboardLayouts.names", names);
        }
    }

    Repeater {
        model: list.layouts
        Column {
            id: lay
            required property string modelData
            required property int index
            readonly property string variant: list.layoutVariants[index] || ""
            readonly property bool open: list.openKey === String(index)
            width: list.width

            Line {
                ui: list.ui
                first: lay.index === 0
                icon: "keyboard"
                title: lay.variant ? list.variantName(lay.modelData, lay.variant) : list.nameOf(lay.modelData)
                detail: (lay.index === 0 ? "First · " : "") + lay.modelData + (lay.variant ? " · " + lay.variant : "")
                active: lay.index === 0
                buttons: (lay.index > 0 ? [{ label: "Make first", key: "first" }] : [])
                         .concat(list.layouts.length > 1 ? [{ icon: "delete", key: "remove" }] : [])
                onClicked: list.openKey = Memo.put("KeyboardLayouts.open", lay.open ? "" : String(lay.index))
                onPressed: k => k === "first" ? list.makeFirst(lay.index) : list.removeLayout(lay.index)
            }
            Choices {
                visible: lay.open
                ui: list.ui
                indent: 54
                label: (list.variants[lay.modelData] || []).length ? "Variant" : "This layout has no variants"
                options: [["", list.nameOf(lay.modelData)]].concat(list.variants[lay.modelData] || [])
                value: lay.variant
                onChosen: v => list.setVariant(lay.index, v)
            }
        }
    }
    Note {
        visible: list.layouts.length === 0
        ui: list.ui
        text: "Using the system's layout (US English unless set elsewhere). Add one to choose."
    }
    // Add one: type to find it.
    Item {
        width: list.width
        height: 56
        Rectangle {
            visible: list.layouts.length > 0
            x: 16; width: parent.width - 32; height: 1
            color: Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.07)
        }
        Text {
            id: addIcon
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: "add"
            font.family: list.ui.iconFont
            font.pixelSize: 22
            color: list.ui.muted
        }
        Field {
            anchors.left: addIcon.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            ui: list.ui
            text: list.query
            placeholder: "Add a layout: type a language or country"
            onEdited: t => list.query = t
            onAccepted: t => { if (list.matches.length) list.addLayout(list.matches[0][0]); }
        }
    }
    Repeater {
        model: list.matches
        Line {
            required property var modelData
            ui: list.ui
            icon: "keyboard"
            title: modelData[1]
            detail: modelData[0]
            buttons: [{ label: "Add", key: "add" }]
            onClicked: list.addLayout(modelData[0])
            onPressed: list.addLayout(modelData[0])
        }
    }
    Option {
        visible: list.layouts.length > 1
        ui: list.ui
        label: "Switch layouts with"
        detail: list.switchOptions.some(o => o[0] === list.switchKeys) ? "" : list.switchKeys
        Segments {
            ui: list.ui
            options: list.switchOptions
            value: list.switchKeys
            onChosen: v => list.setSwitch(v)
        }
    }
}
