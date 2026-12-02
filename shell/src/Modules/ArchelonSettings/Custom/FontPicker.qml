// Appearance › Text (and Lock screen › Advanced): the font for each key in row.keys, each
// line showing the font in use; click one to search the installed fonts (each drawn in
// itself) and pick. Writes SettingsData through the controller; "Default" puts back the
// shell's own font (for the lock screen: the same as the text).
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import "parts"

Column {
    id: fonts
    property var row: ({})
    property var ui: null
    property var controller: null

    property string expanded: ""
    property var families: []

    width: parent ? parent.width : 400

    readonly property var keys: (row && row.keys) || ["fontFamily"]
    // key -> [label, icon, default family, what "Default" means]
    readonly property var about: ({
        fontFamily: ["Text", "text_fields", Theme.defaultFontFamily, ""],
        monoFontFamily: ["Monospace", "code", Theme.defaultMonoFontFamily, ""],
        displayFontFamily: ["Clock and headings", "title", Theme.defaultDisplayFontFamily, ""],
        lockScreenFontFamily: ["Lock screen", "lock", "", "Same as the text"]
    })

    function info(key) { return about[key] || [key, "font_download", "", ""]; }
    function valueOf(key) { return String((controller && controller.get(key)) || ""); }
    function shownName(key) {
        const v = valueOf(key), i = info(key);
        if (!v || v === i[2])
            return i[3] || ((i[2] || "Default") + " (default)");
        return v;
    }

    // The installed fonts, read once when first needed (it's a long list).
    function load() {
        if (families.length === 0)
            families = DCommon.Fonts.selectableFamilies("");
    }

    Repeater {
        model: fonts.keys
        Column {
            id: entry
            required property string modelData
            required property int index
            readonly property bool open: fonts.expanded === modelData
            readonly property var meta: fonts.info(modelData)
            width: fonts.width

            Line {
                ui: fonts.ui
                first: entry.index === 0
                icon: entry.meta[1]
                title: entry.meta[0]
                detail: fonts.shownName(entry.modelData)
                buttons: [{ icon: entry.open ? "expand_less" : "expand_more", key: "more" }]
                onClicked: toggle()
                onPressed: key => toggle()
                function toggle() {
                    fonts.load();
                    fonts.expanded = entry.open ? "" : entry.modelData;
                }
            }
            // A sample in the font in use.
            Text {
                visible: entry.open
                x: 18
                width: fonts.width - 36
                bottomPadding: 6
                text: entry.modelData === "monoFontFamily" ? "fn main() { let x = 0x2A; } // 0O 1lI" : "The quick brown fox jumps over the lazy dog 0123"
                font.family: fonts.valueOf(entry.modelData) || entry.meta[2] || fonts.ui.font
                font.pixelSize: entry.modelData === "displayFontFamily" ? 24 : 16
                color: fonts.ui.text
                elide: Text.ElideRight
            }
            Loader {
                active: entry.open
                visible: active
                width: fonts.width
                sourceComponent: SetPickList {
                    ui: fonts.ui
                    showInFont: true
                    placeholder: "Search fonts"
                    items: [["", entry.meta[3] || "Default (" + entry.meta[2] + ")"]].concat(fonts.families)
                    current: fonts.valueOf(entry.modelData) === entry.meta[2] ? "" : fonts.valueOf(entry.modelData)
                    onPicked: v => {
                        if (fonts.controller)
                            fonts.controller.set(entry.modelData, v || entry.meta[2], -1);
                    }
                }
            }
        }
    }
}
