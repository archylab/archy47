// An app's tray menu, our own rendering of its StatusNotifier menu (replaces
// Modules/DBar/Widgets/TrayMenuContent): QsMenuOpener reads the entries into TrayMenuView;
// a submenu opens in place (QsMenuAnchor asks the app to fill it first). The bar's tray
// widget (ArchelonBar/Widgets/Tray.qml) puts it in a popout under the icon.
import QtQuick
import Quickshell
import qs.Common
import qs.Services

FocusScope {
    id: root

    property var trayItem: null
    property var menuHandle: trayItem?.menu ?? null
    property var anchorWindow: null
    property var ui: ({})
    property real maxHeight: 700
    property var stack: []          // the submenus opened, deepest last

    signal closeRequested()
    signal actionTriggered()

    implicitWidth: view.width
    implicitHeight: view.implicitHeight
    onMenuHandleChanged: stack = []

    readonly property var topMenu: stack.length ? stack[stack.length - 1] : null

    QsMenuOpener {
        id: opener
        menu: root.topMenu ? (root.topMenu.menu || root.topMenu) : root.menuHandle
    }
    QsMenuAnchor {
        id: hydrator
        anchor.window: root.anchorWindow
    }

    readonly property var raw: opener.children ? opener.children.values : []
    readonly property var entries: raw.map(e => ({
                text: (e?.text || "").replace(/_(?=\S)/g, ""),
                icon: e?.icon || "",
                enabled: e?.enabled !== false,
                separator: !!e?.isSeparator,
                check: e?.buttonType === 2 ? 2 : e?.buttonType === 1 ? 1 : 0,
                checked: e?.checkState === 2,
                submenu: !!e?.hasChildren
            }))

    readonly property string key: TrayMenuManager.getTrayItemKey(trayItem)
    readonly property bool hidden: !!key && SessionData.isHiddenTrayId(key)

    function activate(index) {
        const e = raw[index];
        if (!e || e.isSeparator || e.enabled === false)
            return;
        if (e.hasChildren) {
            stack = stack.concat([e]);
            const h = e.menu || e;
            if (typeof h.updateLayout === "function")
                h.updateLayout();
            if (anchorWindow) {
                hydrator.menu = h;
                hydrator.open();
                Qt.callLater(() => hydrator.close());
            }
            return;
        }
        if (typeof e.activate === "function")
            e.activate();
        else if (typeof e.triggered === "function")
            e.triggered();
        actionTriggered();
    }

    TrayMenuView {
        id: view
        focus: true
        height: implicitHeight
        ui: root.ui
        maxHeight: root.maxHeight
        title: root.trayItem?.tooltipTitle || root.trayItem?.title || root.trayItem?.id || "App"
        nested: root.stack.length > 0
        hidden: root.hidden
        entries: root.entries
        onActivated: index => root.activate(index)
        onBack: root.stack = root.stack.slice(0, -1)
        onToggleHidden: {
            if (root.key) {
                if (root.hidden)
                    SessionData.showTrayId(root.key);
                else
                    SessionData.hideTrayId(root.key);
            }
            root.closeRequested();
        }
        onCloseRequested: root.closeRequested()
    }
}
