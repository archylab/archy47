// Lock › Lock screen: the widgets on the lock screen. Click one for its options; the eye
// shows or hides it. Below: add a widget, arrange them on the screen, start over.
// SettingsData.lockScreenWidgetInstances (updateDesktopWidgetInstance / ...Config,
// createDesktopWidgetInstance, removeDesktopWidgetInstance, resetLockScreenWidgets),
// DesktopWidgetRegistry for names and icons, SessionService.lockEditorRequested for the
// on-screen editor. The login screen's own widgets (dms-greeter only) get the same two
// lines at the end. The lock screen (Modules/ArchelonLock) lays the widgets out itself:
// "Preview" shows it without locking.
import QtQuick
import qs.Common
import qs.Services
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property var instances: SettingsData.lockScreenWidgetInstances || []
    property string openId: ""
    property bool adding: false
    property bool resetArmed: false

    function def(type) { return DesktopWidgetRegistry.getWidget(type); }
    function nameOf(inst) { const d = def(inst.widgetType); return inst.name || (d && d.name) || inst.widgetType; }
    function cfg(inst) { return inst.config || {}; }
    function setCfg(inst, key, value) { const u = {}; u[key] = value; SettingsData.updateDesktopWidgetInstanceConfig(inst.id, u); }
    function detailOf(inst) {
        if (inst.enabled === false)
            return "Hidden";
        const c = cfg(inst);
        switch (inst.widgetType) {
        case "lockAuth": return "Always shown";
        case "lockNotifications": return ["Count only", "App names", "Full content"][(c.mode || 1) - 1] || "";
        case "lockDate": return (c.format || "long") === "short" ? "Short date" : "Long date";
        case "lockStatus": return ["Wi-Fi, battery", c.showMediaPlayer !== false ? "media" : "", c.showWeather !== false ? "weather" : ""].filter(x => x).join(", ");
        }
        return "Shown";
    }

    Repeater {
        model: list.instances
        Column {
            id: entry
            required property var modelData
            required property int index
            readonly property bool open: list.openId === modelData.id
            readonly property bool hasOptions: ["lockAuth", "lockDate", "lockNotifications", "lockStatus"].includes(modelData.widgetType)
            readonly property bool fixed: modelData.widgetType === "lockAuth"
            width: list.width

            Line {
                ui: list.ui
                first: entry.index === 0
                icon: (list.def(entry.modelData.widgetType) || {}).icon || "widgets"
                title: list.nameOf(entry.modelData)
                detail: list.detailOf(entry.modelData)
                active: entry.open
                buttons: entry.fixed ? [] : [
                    { icon: entry.modelData.enabled === false ? "visibility_off" : "visibility", key: "show" },
                    { icon: "delete", key: "remove" }
                ]
                onClicked: list.openId = entry.open || !entry.hasOptions ? "" : entry.modelData.id
                onPressed: key => {
                    if (key === "show")
                        SettingsData.updateDesktopWidgetInstance(entry.modelData.id, { enabled: entry.modelData.enabled === false });
                    else if (key === "remove")
                        SettingsData.removeDesktopWidgetInstance(entry.modelData.id);
                }
            }
            Loader {
                width: list.width
                active: entry.open
                visible: active
                sourceComponent: {
                    switch (entry.modelData.widgetType) {
                    case "lockAuth": return authOptions;
                    case "lockDate": return dateOptions;
                    case "lockNotifications": return notifOptions;
                    case "lockStatus": return statusOptions;
                    }
                    return null;
                }
                onLoaded: item.inst = Qt.binding(() => entry.modelData)
            }
        }
    }

    // ---- options, one set per kind of widget --------------------------------------------
    Component {
        id: authOptions
        Column {
            id: ao
            property var inst: ({})
            readonly property var c: list.cfg(inst)
            width: list.width
            Option {
                ui: list.ui; label: "Profile picture"; indent: 54
                Segments {
                    ui: list.ui
                    options: [["always", "Always"], ["typing", "When typing"], ["never", "Never"]]
                    value: ao.c.profileVisibility || (ao.c.showProfileImage === false ? "never" : "always")
                    onChosen: v => list.setCfg(ao.inst, "profileVisibility", v)
                }
            }
            Option {
                ui: list.ui; label: "Password field"; indent: 54
                detail: "When typing: Esc hides it again"
                Segments {
                    ui: list.ui
                    options: [["always", "Always"], ["typing", "When typing"]]
                    value: ao.c.passwordVisibility || (ao.c.showPasswordField === false ? "typing" : "always")
                    onChosen: v => list.setCfg(ao.inst, "passwordVisibility", v)
                }
            }
        }
    }
    Component {
        id: dateOptions
        Column {
            id: dto
            property var inst: ({})
            readonly property var c: list.cfg(inst)
            width: list.width
            Option {
                ui: list.ui; label: "Date"; indent: 54
                detail: SettingsData.lockDateFormat ? "Set by the lock screen date format in Date & time" : ""
                Segments {
                    enabled: !SettingsData.lockDateFormat
                    opacity: enabled ? 1 : 0.5
                    ui: list.ui
                    options: [["short", "Short"], ["long", "Long"]]
                    value: dto.c.format || "long"
                    onChosen: v => list.setCfg(dto.inst, "format", v)
                }
            }
        }
    }
    Component {
        id: notifOptions
        Column {
            id: no
            property var inst: ({})
            readonly property var c: list.cfg(inst)
            width: list.width
            Option {
                ui: list.ui; label: "Show"; indent: 54
                Segments {
                    ui: list.ui
                    options: [[1, "Count only"], [2, "App names"], [3, "Full content"]]
                    value: no.c.mode || 1
                    onChosen: v => list.setCfg(no.inst, "mode", v)
                }
            }
        }
    }
    Component {
        id: statusOptions
        Column {
            id: so
            property var inst: ({})
            readonly property var c: list.cfg(inst)
            width: list.width
            Option {
                ui: list.ui; label: "Media player"; indent: 54
                Toggle { ui: list.ui; checked: so.c.showMediaPlayer !== false; onToggled: on => list.setCfg(so.inst, "showMediaPlayer", on) }
            }
            Option {
                ui: list.ui; label: "Weather"; indent: 54
                detail: SettingsData.weatherEnabled ? "" : "Weather is off in System"
                Toggle { ui: list.ui; checked: so.c.showWeather !== false; onToggled: on => list.setCfg(so.inst, "showWeather", on) }
            }
            Option {
                ui: list.ui; label: "Background behind it"; indent: 54
                Toggle { ui: list.ui; checked: !!so.c.background; onToggled: on => list.setCfg(so.inst, "background", on) }
            }
        }
    }

    // ---- add, arrange, start over ---------------------------------------------------------
    Line {
        ui: list.ui
        icon: list.adding ? "expand_less" : "add"
        title: "Add a widget"
        onClicked: list.adding = !list.adding
    }
    Repeater {
        model: list.adding ? DesktopWidgetRegistry.getListWidgets("lockScreenWidgetInstances").filter(w => w.id !== "lockAuth" && w.id !== "greeterSession") : []
        Line {
            required property var modelData
            ui: list.ui
            icon: modelData.icon || "widgets"
            title: modelData.name || modelData.id
            detail: list.instances.some(i => i.widgetType === modelData.id) ? "Already on the lock screen" : ""
            buttons: [{ label: "Add", key: "add" }]
            function add() {
                SettingsData.createDesktopWidgetInstance(modelData.id, modelData.name || modelData.id,
                                                         DesktopWidgetRegistry.getDefaultConfig(modelData.id), "lockScreenWidgetInstances");
                list.adding = false;
            }
            onClicked: add()
            onPressed: add()
        }
    }
    Line {
        ui: list.ui
        icon: "visibility"
        title: "Preview the lock screen"
        detail: "Esc or a click closes it"
        onClicked: SessionService.lockEditorRequested()
    }
    Line {
        ui: list.ui
        icon: "restart_alt"
        title: list.resetArmed ? "Press again to start over" : "Start over"
        detail: list.resetArmed ? "Puts back the original widgets and layout" : ""
        active: list.resetArmed
        onClicked: {
            if (!list.resetArmed) { list.resetArmed = true; disarm.restart(); return; }
            list.resetArmed = false;
            list.openId = "";
            SettingsData.resetLockScreenWidgets();
        }
        Timer { id: disarm; interval: 4000; onTriggered: list.resetArmed = false }
    }

    // The login screen's own widgets, when it doesn't copy the lock screen (dms-greeter).
    Line {
        visible: GreeterService.available && !SettingsData.greeterFollowLockScreen
        ui: list.ui
        icon: "login"
        title: "Arrange the login screen"
        detail: "Its widgets are set apart from the lock screen's"
        buttons: [{ label: "Start over", key: "reset" }]
        onClicked: SessionService.greeterEditorRequested()
        onPressed: SettingsData.resetGreeterWidgets()
    }
}
