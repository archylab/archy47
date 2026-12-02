// notepadButton: the notepad (its slideout on this screen, or its popout when that is the
// default mode).
import QtQuick
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    readonly property bool popoutMode: SettingsData.notepadDefaultMode === "popout"
    readonly property var slideout: {
        const all = PopoutService.notepadSlideouts || [];
        return all.find(s => s.modelData?.name === root.barScreen?.name) ?? all[0] ?? null;
    }

    BarCell {
        id: cell
        ui: root.ui
        icon: "sticky_note_2"
        open: root.popoutMode ? !!PopoutService.notepadPopout?.visible : !!root.slideout?.isVisible
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        if (root.popoutMode)
            PopoutService.toggleNotepadPopout();
        else
            root.slideout?.toggle();
    }
}
