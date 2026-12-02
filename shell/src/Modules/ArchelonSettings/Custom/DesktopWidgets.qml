// Desktop › Desktop widgets: the widgets on the desktop. Click one to turn it off, rename,
// copy or remove it; where it sits and its look are set on the desktop itself ("Arrange on
// the desktop", the same editor as the desktop's right-click menu). SettingsData
// desktopWidgetInstances + create/update/duplicate/remove, DesktopWidgetRegistry for the kinds.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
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

    // Archelon's own widgets only (no shell plugins).
    readonly property var kinds: (DesktopWidgetRegistry.registeredWidgetsList || []).filter(w => !w.lockOnly && w.type !== "plugin")
    readonly property var instances: (SettingsData.desktopWidgetInstances || []).filter(i => {
        const d = DesktopWidgetRegistry.getWidget(i.widgetType);
        return !d || d.type !== "plugin";
    })
    property string openId: Memo.get("DesktopWidgets.open", "")
    property string armed: ""

    function toggle(id) { openId = Memo.put("DesktopWidgets.open", openId === id ? "" : id); armed = ""; }
    function screen() {
        const name = CompositorService.getFocusedScreenName();
        return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0] || null;
    }
    // The desktop editor is drawn on the desktop: get Settings out of the way first.
    function arrange(instanceId) {
        if (controller)
            controller.hide();
        if (instanceId)
            DesktopWidgetRegistry.editOptions(screen(), instanceId);
        else
            DesktopWidgetRegistry.startEditing(screen(), false);
    }
    function addKind(kind) {
        const inst = SettingsData.createDesktopWidgetInstance(kind.id, kind.name, DesktopWidgetRegistry.getDefaultConfig(kind.id), "desktopWidgetInstances");
        openId = Memo.put("DesktopWidgets.open", inst ? inst.id : "");
    }

    Repeater {
        model: list.instances
        Column {
            id: w
            required property var modelData
            required property int index
            readonly property var kind: DesktopWidgetRegistry.getWidget(modelData.widgetType)
            readonly property bool on: modelData.enabled !== false
            readonly property bool open: list.openId === modelData.id
            width: list.width

            Line {
                ui: list.ui
                first: w.index === 0
                icon: w.kind ? w.kind.icon : "widgets"
                title: w.modelData.name || (w.kind ? w.kind.name : w.modelData.widgetType)
                detail: !w.kind ? "Not available" : !w.on ? "Off" : (w.kind.description || "")
                active: w.on && !!w.kind
                buttons: [{ icon: w.open ? "expand_less" : "expand_more", key: "more" }]
                onClicked: list.toggle(w.modelData.id)
                onPressed: list.toggle(w.modelData.id)
            }
            Column {
                visible: w.open
                width: parent.width
                Option {
                    ui: list.ui
                    indent: 54
                    label: "Show on the desktop"
                    Toggle {
                        ui: list.ui
                        checked: w.on
                        onToggled: on => SettingsData.updateDesktopWidgetInstance(w.modelData.id, { enabled: on })
                    }
                }
                Option {
                    ui: list.ui
                    indent: 54
                    label: "Name"
                    Field {
                        ui: list.ui
                        width: 200
                        text: w.modelData.name || ""
                        placeholder: w.kind ? w.kind.name : ""
                        commitOnBlur: true
                        onAccepted: t => { if (t.trim() && t.trim() !== w.modelData.name) SettingsData.updateDesktopWidgetInstance(w.modelData.id, { name: t.trim() }); }
                    }
                }
                Option {
                    ui: list.ui
                    indent: 54
                    label: list.armed === w.modelData.id ? "Press again to remove it" : "Place, size and look"
                    Row {
                        spacing: 6
                        Pill {
                            ui: list.ui
                            label: "On the desktop…"
                            visible: !!w.kind && w.on
                            onClicked: list.arrange(w.modelData.id)
                        }
                        Pill {
                            ui: list.ui
                            label: "Copy"
                            visible: !!w.kind
                            onClicked: SettingsData.duplicateDesktopWidgetInstance(w.modelData.id)
                        }
                        Pill {
                            ui: list.ui
                            label: "Remove"
                            danger: true
                            onClicked: {
                                if (list.armed !== w.modelData.id)
                                    return list.armed = w.modelData.id;
                                Memo.put("DesktopWidgets.open", "");
                                SettingsData.removeDesktopWidgetInstance(w.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }
    Line {
        ui: list.ui
        first: list.instances.length === 0
        icon: "add"
        title: "Add a widget"
        buttons: list.openId === "add" ? [{ icon: "expand_less", key: "x" }] : []
        onClicked: list.toggle("add")
        onPressed: list.toggle("add")
    }
    Column {
        visible: list.openId === "add"
        width: list.width
        Repeater {
            model: list.kinds
            Line {
                required property var modelData
                ui: list.ui
                icon: modelData.icon || "widgets"
                title: modelData.name
                detail: modelData.description || ""
                buttons: [{ label: "Add", key: "add" }]
                onClicked: list.addKind(modelData)
                onPressed: list.addKind(modelData)
            }
        }
    }
    Line {
        visible: list.instances.length > 0
        ui: list.ui
        icon: "open_with"
        title: "Arrange on the desktop"
        detail: "Drag widgets around and resize them; Esc when done"
        onClicked: list.arrange("")
    }
}
