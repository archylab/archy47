// Privacy & Security › Clipboard: clipboard history on or off, how much it keeps and for
// how long. Size limits and the buttons on each item sit behind "More". The history is
// cliphist's, recorded by the shell: ClipboardService.config / setConfig(key, value); the
// item buttons are SettingsData.clipboardVisibleEntryActions.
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

    readonly property var config: ClipboardService.config
    readonly property bool loaded: ClipboardService.configLoaded
    readonly property bool failed: false
    property bool more: false
    readonly property bool on: loaded && !config.disabled

    function save(key, value) {
        ClipboardService.setConfig(key, value);
    }
    // The usual choices, plus the stored value when it is none of them.
    function withCurrent(options, value, label) {
        return options.some(o => o[0] === value) ? options : options.concat([[value, label(value)]]);
    }
    readonly property var actionKeys: [["copy", "Copy"], ["paste", "Paste"], ["pin", "Pin"], ["edit", "Edit"], ["delete", "Delete"]]
    readonly property var shownActions: SettingsData.clipboardVisibleEntryActions || ["pin", "edit", "delete"]

    Switchline {
        ui: list.ui
        label: "Clipboard history"
        detail: !ClipboardService.clipboardAvailable ? "Needs cliphist and wl-clipboard" : list.failed ? "Couldn't read the settings"
              : !list.loaded ? "…" : list.on ? "Press Super+V to paste something you copied before" : "Off: only the last thing you copied is kept"
        checked: list.on
        onToggled: on => { if (list.loaded) list.save("disabled", !on); }
    }
    Option {
        visible: list.on
        ui: list.ui
        label: "Keep"
        Segments {
            ui: list.ui
            value: list.config.maxHistory === undefined ? 100 : list.config.maxHistory
            options: list.withCurrent([[50, "50"], [100, "100"], [500, "500"], [1000, "1,000"], [-1, "No limit"]], value,
                                      v => v <= 0 ? "No limit" : Number(v).toLocaleString(Qt.locale(), "f", 0))
            onChosen: v => list.save("maxHistory", v)
        }
    }
    Option {
        visible: list.on
        ui: list.ui
        label: "Forget after"
        Segments {
            ui: list.ui
            value: list.config.autoClearDays || 0
            options: list.withCurrent([[1, "A day"], [7, "A week"], [30, "A month"], [0, "Never"]], value, v => v + " days")
            onChosen: v => list.save("autoClearDays", v)
        }
    }
    Option {
        visible: list.on
        ui: list.ui
        label: "Clear when you log in"
        detail: "Pinned items stay"
        Toggle { ui: list.ui; checked: !!list.config.clearAtStartup; onToggled: on => list.save("clearAtStartup", on) }
    }
    Line {
        visible: list.on
        ui: list.ui
        icon: list.more ? "expand_less" : "more_horiz"
        title: "More"
        detail: list.more ? "" : "Size limits, buttons on each item"
        onClicked: list.more = !list.more
    }
    Option {
        visible: list.on && list.more
        ui: list.ui
        label: "Largest item"
        detail: "Bigger copies (large images) aren't kept"
        Segments {
            ui: list.ui
            value: list.config.maxEntrySize || 5242880
            options: list.withCurrent([[1048576, "1 MB"], [5242880, "5 MB"], [10485760, "10 MB"], [52428800, "50 MB"]], value,
                                      v => Math.round(v / 1048576) + " MB")
            onChosen: v => list.save("maxEntrySize", v)
        }
    }
    Option {
        visible: list.on && list.more
        ui: list.ui
        label: "Pinned items"
        Segments {
            ui: list.ui
            value: list.config.maxPinned || 25
            options: list.withCurrent([[10, "10"], [25, "25"], [50, "50"], [100, "100"]], value, v => String(v))
            onChosen: v => list.save("maxPinned", v)
        }
    }
    Option {
        visible: list.on && list.more
        ui: list.ui
        label: "Buttons on each item"
        Row {
            spacing: 4
            Repeater {
                model: list.actionKeys
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool shown: list.shownActions.includes(modelData[0])
                    height: 28
                    width: chipText.implicitWidth + 22
                    radius: list.ui.radius
                    color: shown ? Qt.rgba(list.ui.accent.r, list.ui.accent.g, list.ui.accent.b, 0.22)
                                 : Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.05)
                    Text {
                        id: chipText
                        anchors.centerIn: parent
                        text: chip.modelData[1]
                        font.family: list.ui.font
                        font.pixelSize: 12
                        color: chip.shown ? list.ui.accent : list.ui.muted
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const k = chip.modelData[0];
                            const others = list.shownActions.filter(a => a !== k);
                            SettingsData.set("clipboardVisibleEntryActions", chip.shown ? others : others.concat([k]));
                        }
                    }
                }
            }
        }
    }
}
