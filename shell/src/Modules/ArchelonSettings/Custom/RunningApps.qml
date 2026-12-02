// Apps › App names and icons: rules that turn a window's odd app ID into the right app, so
// it gets its name and icon. Click a rule to edit it; the bin removes it.
// SettingsData.appIdSubstitutions (addAppIdSubstitution, updateAppIdSubstitution,
// removeAppIdSubstitution, getDefaultAppIdSubstitutions, resetAppIdSubstitutions).
import QtQuick
import qs.Common
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property var rules: SettingsData.appIdSubstitutions || []
    readonly property bool changed: JSON.stringify(rules) !== JSON.stringify(SettingsData.getDefaultAppIdSubstitutions())
    readonly property var types: [["exact", "Is"], ["contains", "Contains"], ["regex", "Matches (regex)"]]
    property int openIndex: -1

    function typeLabel(t) { const o = types.find(x => x[0] === t); return o ? o[1] : t; }

    Repeater {
        model: list.rules
        Column {
            id: rule
            required property var modelData
            required property int index
            readonly property bool open: list.openIndex === index
            width: list.width
            function save(pattern, replacement, type) {
                SettingsData.updateAppIdSubstitution(rule.index, pattern, replacement, type);
            }
            Line {
                ui: list.ui
                first: rule.index === 0
                icon: "swap_horiz"
                title: (rule.modelData.pattern || "(empty)") + "  →  " + (rule.modelData.replacement || "(empty)")
                detail: "App ID " + list.typeLabel(rule.modelData.type).toLowerCase() + " “" + (rule.modelData.pattern || "") + "”"
                active: rule.open
                buttons: [{ icon: "delete", key: "remove" }]
                onClicked: list.openIndex = rule.open ? -1 : rule.index
                onPressed: { list.openIndex = -1; SettingsData.removeAppIdSubstitution(rule.index); }
            }
            Option {
                visible: rule.open
                ui: list.ui; indent: 54; label: "When the app ID"
                Segments {
                    ui: list.ui
                    options: list.types
                    value: rule.modelData.type
                    onChosen: v => rule.save(rule.modelData.pattern, rule.modelData.replacement, v)
                }
            }
            Option {
                visible: rule.open
                ui: list.ui; indent: 54; label: "This text"
                Field {
                    ui: list.ui; width: 260; mono: true; commitOnBlur: true
                    text: rule.modelData.pattern
                    placeholder: "e.g. steam_app_"
                    onAccepted: t => { if (t !== rule.modelData.pattern) rule.save(t, rule.modelData.replacement, rule.modelData.type); }
                }
            }
            Option {
                visible: rule.open
                ui: list.ui; indent: 54; label: "Treat it as"
                detail: "An app ID or icon name"
                Field {
                    ui: list.ui; width: 260; mono: true; commitOnBlur: true
                    text: rule.modelData.replacement
                    placeholder: "e.g. steam"
                    onAccepted: t => { if (t !== rule.modelData.replacement) rule.save(rule.modelData.pattern, t, rule.modelData.type); }
                }
            }
        }
    }
    Line {
        ui: list.ui
        first: list.rules.length === 0
        icon: "add"
        title: "Add a rule"
        onClicked: {
            SettingsData.addAppIdSubstitution("", "", "exact");
            list.openIndex = list.rules.length - 1;
        }
    }
    Line {
        visible: list.changed
        ui: list.ui
        icon: "restart_alt"
        title: "Back to the original rules"
        onClicked: { list.openIndex = -1; SettingsData.resetAppIdSubstitutions(); }
    }
}
