// systemTray: the apps' tray icons, in the order saved (SessionData.trayItemOrder). A click
// activates an app (or opens its menu when that's all it has), right click its menu, middle
// click its secondary action. Icons hidden from their menu stay behind a chevron. The menu
// is Archelon's own (ArchelonPopouts/TrayMenu.qml) in a popout under the icon.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.SystemTray
import qs.Common
import qs.DCommon.Common
import qs.Services
import qs.Widgets
import qs.Modules.ArchelonPopouts as ArchelonPopouts
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: face.implicitWidth
    shown: items.length > 0 && SettingsData.getFilteredScreens("systemTray").includes(root.barScreen)

    readonly property var items: TrayMenuManager.sortByPreferredOrder(TrayMenuManager.filterEnvHidden(SystemTray.items.values), SessionData.trayItemOrder)
    property bool showHidden: false
    property int openIndex: -1

    // The popouts' look (as the control centre's), for the menu.
    readonly property var menuUi: ({
        surface: Theme.surfaceContainer,
        alpha: SettingsData.popupTransparency,
        text: Theme.surfaceText,
        muted: Theme.surfaceVariantText,
        accent: Theme.primary,
        onAccent: Theme.primaryText,
        danger: Theme.error,
        font: Theme.fontFamily,
        mono: Theme.monoFontFamily,
        iconFont: Fonts.icons,
        radius: Theme.cornerRadius
    })

    BarTray {
        id: face
        ui: root.ui
        showHidden: root.showHidden
        openIndex: menuPopout.shouldBeVisible ? root.openIndex : -1
        items: root.items.map(item => ({
                    source: TrayMenuManager.iconSourceFor(item),
                    hidden: SessionData.isHiddenTrayId(TrayMenuManager.getTrayItemKey(item, root.items))
                }))
        onToggleHidden: root.showHidden = !root.showHidden
        onClicked: (index, button, anchor) => root.press(index, button, anchor)
    }

    function press(index, button, anchor) {
        const item = root.items[index];
        if (!item)
            return;
        if (button === Qt.MiddleButton) {
            item.secondaryActivate();
            return;
        }
        if (button === Qt.LeftButton && !item.onlyMenu) {
            item.activate();
            return;
        }
        if (!item.hasMenu) {
            const p = anchor.mapToGlobal(anchor.width / 2, anchor.height);
            TrayMenuManager.callContextMenuFallback(item.id, Math.round(p.x), Math.round(p.y));
            return;
        }
        openMenu(index, anchor);
    }

    function openMenu(index, anchor) {
        const item = root.items[index];
        root.openIndex = index;
        menuState.trayItem = item;
        menuState.menuHandle = item?.menu ?? null;
        root.bar.ensureVisible(root);
        root.bar.positionPopout(menuPopout, anchor, root.section, true);
        PopoutManager.closeAllPopouts();
        TrayMenuManager.registerMenu(root.barScreen.name, menuPopout);
        PopoutManager.requestPopout(menuPopout, undefined, "tray-menu-" + (item?.id ?? ""));
    }

    // Another app asked for its menu (TrayMenuManager, e.g. from a shortcut).
    Connections {
        target: TrayMenuManager
        function onOpenTrayMenuRequested() {
            const request = TrayMenuManager.claimMenuRequest(root.barScreen?.name);
            if (!request)
                return;
            const item = TrayMenuManager.findTrayItem(request.itemId);
            const index = root.items.indexOf(item);
            if (item?.hasMenu && index >= 0)
                root.openMenu(index, face);
        }
    }

    QtObject {
        id: menuState
        property var trayItem: null
        property var menuHandle: null
        property real width: 280
        property real height: 200
    }

    function closeMenu() {
        if (TrayMenuManager.activeTrayMenus[root.barScreen?.name] === menuPopout)
            TrayMenuManager.unregisterMenu(root.barScreen.name);
        menuPopout.close();
    }

    DPopout {
        id: menuPopout
        layerNamespace: "archelon:tray-menu"
        screen: root.barScreen
        popupWidth: menuState.width
        popupHeight: menuState.height
        contentHandlesKeys: true
        onOpened: menuPopout.contentLoader.item?.forceActiveFocus()
        onBackgroundClicked: root.closeMenu()
        onPopoutClosed: {
            if (TrayMenuManager.activeTrayMenus[root.barScreen?.name] === menuPopout)
                TrayMenuManager.unregisterMenu(root.barScreen.name);
        }
        content: Component {
            ArchelonPopouts.TrayMenu {
                focus: true
                ui: root.menuUi
                trayItem: menuState.trayItem
                menuHandle: menuState.menuHandle
                anchorWindow: menuPopout.contentWindow
                maxHeight: Math.max(120, (root.barScreen?.height ?? 800) - 120)
                onImplicitWidthChanged: menuState.width = implicitWidth
                onImplicitHeightChanged: menuState.height = implicitHeight
                Component.onCompleted: {
                    menuState.width = implicitWidth;
                    menuState.height = implicitHeight;
                    forceActiveFocus();
                }
                onCloseRequested: root.closeMenu()
                onActionTriggered: closeSoon.restart()
            }
        }
    }

    Timer {
        id: closeSoon
        interval: 80
        onTriggered: root.closeMenu()
    }
}
