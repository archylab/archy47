// Desktop › Bar: what's on the bar chosen in BarList, in its three parts. Click a widget for
// its options; the arrows move it (past the end of a part into the next one); "Add" under
// each part lists what can go there. SettingsData.updateBarConfig / addBarWidget /
// updateBarWidget, BarWidgetCatalog for names and icons, widget options through
// SettingsData.widgetOption (defaults in Common/settings/BarWidgetDefaults.js).
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.Services
import "parts"
import "parts/Memo.js" as Memo
import "../../ArchelonBar/bar.js" as Bar
import "../../../Services/plugins.js" as PluginJs

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property var bar: {
        const bars = (SettingsData.barConfigs || []).filter(b => b && !SettingsData.isDotBarConfig(b));
        const id = controller ? controller.barId : "";
        return bars.find(b => b.id === id) || bars[0] || null;
    }
    readonly property bool vertical: !!bar && (bar.position === SettingsData.Position.Left || bar.position === SettingsData.Position.Right)
    readonly property var sections: [
        { id: "left", name: vertical ? "Top" : "Left" },
        { id: "center", name: vertical ? "Middle" : "Centre" },
        { id: "right", name: vertical ? "Bottom" : "Right" }
    ]
    property string openKey: Memo.get("BarWidgets.open", "")     // "left:2", or "add:left"

    function toggle(key) { openKey = Memo.put("BarWidgets.open", openKey === key ? "" : key); }
    function idOf(w) { return typeof w === "string" ? w : (w.id || w.widgetId || ""); }
    function entries(section) { return bar ? (bar[section + "Widgets"] || []) : []; }
    function def(id) {
        const plugin = ArchelonPluginHost.widgetDef(id);
        return plugin ? PluginJs.catalogEntry(plugin) : BarWidgetCatalog.widgets.find(w => w.id === id) || null;
    }

    // What can be added: what Archelon Bar draws (Modules/ArchelonBar/bar.js), not a
    // one-of-a-kind widget already on the bar, nothing that can't work here.
    readonly property var addable: BarWidgetCatalog.widgets.filter(w => {
        if (!Bar.supported(w.id))
            return false;
        if (w.single && bar && SettingsData.barWidgetEntry(bar, w.id))
            return false;
        if (["cpuUsage", "memUsage", "diskUsage", "cpuTemp", "network_speed_monitor"].includes(w.id) && !DgopService.dgopAvailable)
            return false;
        if (w.id === "systemUpdate" && !SystemUpdateService.sysupdateAvailable)
            return false;
        return true;
    }).concat(ArchelonPluginHost.widgetsAt("bar").filter(d => !(bar && SettingsData.barWidgetEntry(bar, d.key))).map(d => PluginJs.catalogEntry(d)))

    function write(updates) {
        if (bar)
            SettingsData.updateBarConfig(bar.id, updates);
    }
    function remove(section, index) {
        const l = entries(section).slice();
        l.splice(index, 1);
        const u = {};
        u[section + "Widgets"] = l;
        openKey = Memo.put("BarWidgets.open", "");
        write(u);
    }
    // Up/down by one; off the end of a part, into the next part.
    function shift(section, index, delta) {
        const order = ["left", "center", "right"];
        const from = entries(section).slice();
        const target = index + delta;
        if (target >= 0 && target < from.length) {
            const w = from.splice(index, 1)[0];
            from.splice(target, 0, w);
            const u = {};
            u[section + "Widgets"] = from;
            openKey = Memo.put("BarWidgets.open", openKey === section + ":" + index ? section + ":" + target : openKey);
            write(u);
            return;
        }
        const si = order.indexOf(section) + delta;
        if (si < 0 || si >= order.length)
            return;
        const next = order[si];
        const to = entries(next).slice();
        const w = from.splice(index, 1)[0];
        if (delta > 0)
            to.unshift(w);
        else
            to.push(w);
        const u = {};
        u[section + "Widgets"] = from;
        u[next + "Widgets"] = to;
        openKey = Memo.put("BarWidgets.open", delta > 0 ? next + ":0" : next + ":" + (to.length - 1));
        write(u);
    }
    function setOption(section, index, key, value) {
        const u = {};
        u[key] = value;
        if (bar)
            SettingsData.updateBarWidget(bar.id, section, index, u);
    }
    function option(id, w, key) { return SettingsData.widgetOption(id, typeof w === "string" ? null : w, key); }

    // The options Archelon Bar's widgets read, per widget: [key, label, [[value, label], ...]?].
    readonly property var options: ({
        workspaceSwitcher: [["showWorkspaceIndex", "Show numbers"], ["showWorkspaceName", "Show names"],
                            ["showOccupiedWorkspacesOnly", "Only workspaces in use"],
                            ["showSpecialWorkspaces", "Show scratchpads"], ["reverseScrolling", "Reverse scrolling"]],
        focusedWindow: [["focusedWindowCompactMode", "Compact"]],
        clock: [["clockDateOrder", "Order", [["timeFirst", "Time first"], ["dateFirst", "Date first"]]],
                ["clockCompactMode", "Time only"]],
        battery: [["showBatteryPercent", "Show the percentage"], ["showBatteryPercentOnlyOnBattery", "Only when unplugged"],
                  ["showBatteryTime", "Show time left"]],
        controlCenterButton: [["showNetworkIcon", "Network"], ["showVpnIcon", "VPN"], ["showBluetoothIcon", "Bluetooth"],
                              ["showAudioIcon", "Volume"], ["showAudioPercent", "Volume level"], ["showMicIcon", "Microphone"],
                              ["showBatteryIcon", "Battery"],
                              ["showDoNotDisturbIcon", "Do not disturb"], ["showIdleInhibitorIcon", "Keep awake"]],
        privacyIndicator: [["privacyShowMicIcon", "Microphone in use"], ["privacyShowCameraIcon", "Camera in use"],
                           ["privacyShowScreenShareIcon", "Screen being shared"]],
        keyboard_layout_name: [["keyboardLayoutNameShowIcon", "Show an icon"], ["keyboardLayoutNameCompactMode", "Compact"]],
        memUsage: [["showSwap", "Include swap"], ["showInGb", "In GB"]],
        network_speed_monitor: [["compactMode", "Compact"], ["hideWhenIdle", "Hide when idle"]],
        systemUpdate: [["hideWhenIdle", "Hide when up to date"]]
    })

    Repeater {
        model: list.bar ? list.sections : []
        Column {
            id: part
            required property var modelData
            required property int index
            readonly property string sid: modelData.id
            readonly property var items: list.entries(sid)
            width: list.width

            // The part's heading.
            Item {
                width: parent.width
                height: 34
                Rectangle {
                    visible: part.index > 0
                    x: 16; width: parent.width - 32; height: 1
                    color: Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.07)
                }
                Text {
                    x: 18
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    text: part.modelData.name + (part.items.length ? " · " + part.items.length : "")
                    font.family: list.ui.font
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: list.ui.muted
                }
            }
            Repeater {
                model: part.items
                Column {
                    id: wl
                    required property var modelData
                    required property int index
                    readonly property string wid: list.idOf(modelData)
                    readonly property var info: list.def(wid)
                    readonly property bool shown: typeof modelData === "string" || modelData.enabled !== false
                    readonly property string key: part.sid + ":" + index
                    readonly property bool open: list.openKey === key
                    readonly property var opts: list.options[wid] || []
                    width: list.width

                    Line {
                        ui: list.ui
                        first: wl.index === 0
                        icon: wl.info ? wl.info.icon : "extension"
                        title: wl.info ? wl.info.text : (wl.wid || "Unknown")
                        detail: !wl.info || !Bar.supported(wl.wid) ? "Not shown on this bar" : !wl.shown ? "Hidden" : wl.wid === "spacer" ? (list.option("spacer", wl.modelData, "size") + " px") : ""
                        active: false
                        buttons: [{ icon: "arrow_upward", key: "up" }, { icon: "arrow_downward", key: "down" }]
                        onClicked: list.toggle(wl.key)
                        onPressed: k => list.shift(part.sid, wl.index, k === "up" ? -1 : 1)
                    }
                    Column {
                        visible: wl.open
                        width: parent.width
                        Option {
                            ui: list.ui
                            indent: 54
                            label: "Show on the bar"
                            detail: "Off keeps its place without showing it"
                            Toggle {
                                ui: list.ui
                                checked: wl.shown
                                onToggled: on => list.setOption(part.sid, wl.index, "enabled", on)
                            }
                        }
                        Option {
                            visible: wl.wid === "spacer"
                            ui: list.ui
                            indent: 54
                            label: "Width"
                            Stepper {
                                ui: list.ui
                                value: Number(list.option("spacer", wl.modelData, "size")) || 20
                                min: 4; max: 200; step: 4
                                format: v => v + " px"
                                onChanged: v => list.setOption(part.sid, wl.index, "size", v)
                            }
                        }
                        Repeater {
                            model: wl.opts
                            Option {
                                id: opt
                                required property var modelData
                                readonly property string okey: modelData[0]
                                readonly property var value: list.option(wl.wid, wl.modelData, okey)
                                ui: list.ui
                                indent: 54
                                label: modelData[1]
                                Toggle {
                                    visible: !opt.modelData[2]
                                    ui: list.ui
                                    checked: !!opt.value
                                    onToggled: on => list.setOption(part.sid, wl.index, opt.okey, on)
                                }
                                Segments {
                                    visible: !!opt.modelData[2]
                                    ui: list.ui
                                    options: opt.modelData[2] || []
                                    value: opt.value
                                    onChosen: v => list.setOption(part.sid, wl.index, opt.okey, v)
                                }
                            }
                        }
                        Option {
                            ui: list.ui
                            indent: 54
                            label: wl.info ? wl.info.description : ""
                            Pill {
                                ui: list.ui
                                label: "Remove"
                                danger: true
                                onClicked: list.remove(part.sid, wl.index)
                            }
                        }
                    }
                }
            }
            Line {
                ui: list.ui
                first: part.items.length === 0
                icon: "add"
                title: "Add to the " + part.modelData.name.toLowerCase()
                buttons: list.openKey === "add:" + part.sid ? [{ icon: "expand_less", key: "x" }] : []
                onClicked: list.toggle("add:" + part.sid)
                onPressed: list.toggle("add:" + part.sid)
            }
            Flow {
                visible: list.openKey === "add:" + part.sid
                x: 18
                width: list.width - 36
                spacing: 6
                bottomPadding: 12
                Repeater {
                    model: list.addable
                    Rectangle {
                        id: chip
                        required property var modelData
                        height: 32
                        width: chipRow.implicitWidth + 20
                        radius: list.ui.radius
                        color: chipMouse.containsMouse ? Qt.rgba(list.ui.accent.r, list.ui.accent.g, list.ui.accent.b, 0.22)
                                                       : Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.06)
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: chip.modelData.icon
                                font.family: list.ui.iconFont
                                font.pixelSize: 16
                                color: list.ui.accent
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: chip.modelData.text
                                font.family: list.ui.font
                                font.pixelSize: 12
                                color: list.ui.text
                            }
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!list.bar)
                                    return;
                                const at = part.items.length;
                                list.openKey = Memo.put("BarWidgets.open", part.sid + ":" + at);
                                SettingsData.addBarWidget(list.bar.id, part.sid, chip.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }
    Note {
        visible: !list.bar
        ui: list.ui
        text: "There's no bar to edit."
    }
}
