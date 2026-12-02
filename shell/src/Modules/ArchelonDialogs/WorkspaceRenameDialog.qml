// Name the workspace you're on (an empty name goes back to its number). Replaces
// Modals/WorkspaceRenameModal; `archelon-shell ipc call workspace-rename ...` uses show(name), hide(),
// visible and focusedWorkspaceName().
import QtQuick
import Quickshell
import qs.Services
import "views"

Scope {
    id: root
    readonly property bool visible: win.shown

    function focusedWorkspaceName() {
        if (CompositorService.isHyprland)
            return HyprlandService.focusedWorkspaceName();
        return "";
    }
    function show(name) {
        win.open();
        view.reset({ name: name || "" });
    }
    function hide() {
        win.close();
    }
    function rename(name) {
        if (CompositorService.isHyprland)
            HyprlandService.renameWorkspace(name);
        hide();
    }

    DialogWindow {
        id: win
        layer: "archelon:workspace-rename"
        cardWidth: 380
        topRatio: 0.3
        onDismissed: root.hide()
        FormView {
            id: view
            ui: win.ui
            focus: true
            form: ({ icon: "edit", title: "Name this workspace", subtitle: "Leave it empty for just its number",
                     fields: [{ key: "name", label: "Name", placeholder: "Writing, Music, …" }], required: [], action: "Rename" })
            onSubmit: v => root.rename((v.name || "").trim())
            onCancel: root.hide()
        }
    }
}
