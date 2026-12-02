// System › Language & region: the shell's language, and the language dates and times are
// written in. Each line shows the current one; click it to pick another (search when
// the list is long). SessionData.locale / timeLocale ("" = the system's), the choices
// from I18n.presentLocales (the translations the shell has).
import QtQuick
import qs.Common
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property string openKey: ""
    property string query: ""
    readonly property var keys: [
        { key: "locale", label: "Language", icon: "translate", hint: "Menus, buttons and messages" },
        { key: "timeLocale", label: "Dates and times", icon: "calendar_today", hint: "Day and month names, number formats" }
    ]

    function nameOf(code) {
        if (!code)
            return "System default";
        const loc = I18n.presentLocales[code];
        const n = loc ? loc.nativeLanguageName : "";
        return n ? n[0].toUpperCase() + n.slice(1) : code;
    }
    function options() {
        const q = query.trim().toLowerCase();
        return [""].concat(Object.keys(I18n.presentLocales).sort((a, b) => nameOf(a).localeCompare(nameOf(b))))
            .filter(c => !q || nameOf(c).toLowerCase().includes(q) || c.toLowerCase().includes(q));
    }

    Repeater {
        model: list.keys
        Column {
            id: item
            required property var modelData
            required property int index
            readonly property bool open: list.openKey === modelData.key
            readonly property string value: SessionData[modelData.key] || ""
            width: list.width
            Line {
                ui: list.ui
                first: item.index === 0
                icon: item.modelData.icon
                title: item.modelData.label
                detail: list.nameOf(item.value) + (item.open ? "" : " · " + item.modelData.hint)
                active: item.open
                buttons: [{ icon: item.open ? "expand_less" : "expand_more", key: "open" }]
                onClicked: toggle()
                onPressed: toggle()
                function toggle() { list.query = ""; list.openKey = item.open ? "" : item.modelData.key; }
            }
            Item {
                visible: item.open && Object.keys(I18n.presentLocales).length > 8
                width: list.width
                height: 46
                Field {
                    x: 54
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(300, parent.width - 72)
                    ui: list.ui
                    placeholder: "Search languages"
                    text: list.query
                    onEdited: t => list.query = t
                }
            }
            Repeater {
                model: item.open ? list.options() : []
                Line {
                    required property string modelData
                    ui: list.ui
                    height: 44
                    icon: modelData === item.value ? "radio_button_checked" : "radio_button_unchecked"
                    title: list.nameOf(modelData)
                    detail: modelData
                    active: modelData === item.value
                    onClicked: { SessionData.set(item.modelData.key, modelData); list.openKey = ""; }
                }
            }
        }
    }
}
