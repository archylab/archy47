// Clipboard history (Super + V): search what you copied, paste it with Enter, pin what you
// need again, delete, clear. The history is cliphist's (ClipboardService records it). Replaces
// Modals/Clipboard (ClipboardHistoryModal and its popout); PopoutService.clipboardHistoryModal
// is this: show(), hide(), toggle(), instantHide(), shouldBeVisible, activeTab.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "views"
import "dialogs.js" as D

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    property string activeTab: "recents"
    property var images: ({})          // entry id -> image URL, while open
    property var requested: ({})       // entry ids whose image is on its way
    property bool clearArmed: false

    readonly property var entries: activeTab === "saved" ? ClipboardService.pinnedEntries : ClipboardService.unpinnedEntries

    function show() {
        clearArmed = false;
        images = {};
        requested = {};
        ClipboardService.activeTab = activeTab;
        ClipboardService.searchText = "";
        win.open();
        view.query = "";
        view.selected = 0;
        ClipboardService.reset();
        ClipboardService.refresh();
        Qt.callLater(view.focusInput);
    }
    function hide() {
        win.close();
        images = {};
        requested = {};
    }
    function instantHide() { hide(); }
    function toggle() { win.shown ? hide() : show(); }

    function setTab(t) {
        activeTab = t;
        ClipboardService.activeTab = t;
        view.selected = 0;
        clearArmed = false;
        ClipboardService.updateFilteredModel();
    }
    function entry(i) { return entries[i] || null; }
    function paste(i) {
        const e = entry(i);
        if (e)
            ClipboardService.pasteEntry(e, () => root.hide());
    }
    function togglePin(i) {
        const e = entry(i);
        if (!e)
            return;
        if (e.pinned)
            ClipboardService.unpinEntry(e);
        else
            ClipboardService.pinEntry(e);
        ClipboardService.refresh();
    }
    function remove(i) {
        const e = entry(i);
        if (e)
            ClipboardService.deleteEntry(e);
    }
    function loadImage(i) {
        const e = entry(i);
        if (!e || images[e.id] !== undefined || requested[e.id] || !ClipboardService.canPreviewEntry(e))
            return;
        const id = e.id;
        // Not `images`: rows are a binding on it, and this runs while they are being built.
        requested[id] = true;
        ClipboardService.loadImage(e, url => {
            if (!win.shown)
                return;
            const n = Object.assign({}, root.images);
            n[id] = url;
            root.images = n;
        });
    }

    Ref {
        service: ClipboardService
        active: win.shown
    }

    DialogWindow {
        id: win
        layer: "archelon:clipboard"
        cardWidth: 640
        topRatio: 0.3
        onDismissed: root.hide()
        ClipboardView {
            id: view
            ui: win.ui
            focus: true
            icon: "content_paste"
            title: "Clipboard"
            subtitle: ClipboardService.pasteAvailable ? "Enter pastes into the window you were in" : "Enter copies it, ready to paste"
            available: ClipboardService.clipboardAvailable
            tab: root.activeTab
            pinnedCount: ClipboardService.pinnedCount
            clearArmed: root.clearArmed
            rows: root.entries.map(e => ({
                id: e.id, isImage: !!e.isImage, pinned: !!e.pinned,
                image: e.isImage ? (root.images[e.id] || "") : "",
                text: e.isImage ? "Picture" : D.oneLine(ClipboardService.getEntryPreview(e), 200),
                detail: e.isImage ? D.oneLine(ClipboardService.getEntryPreview(e), 80)
                      : (e.size > ClipboardService.longTextThreshold ? Math.round(e.size / 100) / 10 + " k characters" : "")
            }))
            onSearched: t => {
                ClipboardService.searchText = t;
                ClipboardService.updateFilteredModel();
            }
            onTabChosen: t => root.setTab(t)
            onPaste: i => root.paste(i)
            onPin: i => root.togglePin(i)
            onRemove: i => root.remove(i)
            onNeedImage: i => root.loadImage(i)
            onPressed: key => {
                if (key === "clear") {
                    if (!root.clearArmed) {
                        root.clearArmed = true;
                        return;
                    }
                    root.clearArmed = false;
                    ClipboardService.clearAll();
                    return;
                }
                root.hide();
            }
        }
    }
}
