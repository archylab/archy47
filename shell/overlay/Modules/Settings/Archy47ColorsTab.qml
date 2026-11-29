// Archy47: replaces the shell's theme picker, theme registry, app theming and palette
// pages. Colours for the whole desktop come from `archy47-theme`, so nothing here can
// set them differently.
import QtQuick
import qs.Common
import qs.Modules.Settings.Widgets

Item {
    id: root

    property var parentModal: null

    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    SettingsPage {
        SettingsCard {
            title: "Colours"
            iconName: "palette"

            SettingsNoteRow {
                noteIconName: "palette"
                tint: Theme.primary
                tintBackground: Theme.primaryContainer
                text: "Archy47 sets the colours for the whole desktop: this shell, window borders, apps, terminal and editors.\n\nTo change them, run in a terminal:\n  archy47-theme crimson\n\nChoices: crimson, ember, amber, forest, ocean, indigo, violet, rose, mono, wallpaper (colours from your wallpaper), or any #rrggbb colour. Add dark or light to switch mode."
            }
        }
    }
}
