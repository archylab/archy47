// Archelon Bar on one screen: the layer-shell strip on the top (or bottom) edge, its
// exclusive zone, auto-hide, and the widgets, each loaded from Widgets/ by bar.js. It is
// also the "surface" the widgets register with BarWidgetService under, so popouts anchor
// under the widget that opened them (popupAnchor / positionPopout below), and it answers
// the calls IPC and other parts of the shell make on a bar window (triggerControlCenter,
// triggerDashTab, containsGlobalPoint...).
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.DCommon.Common
import qs.Services
import qs.Widgets
import "bar.js" as Bar

PanelWindow {
    id: win

    readonly property var log: Log.scoped("ArchelonBar")

    required property var modelData       // the screen, from Variants
    required property var barConfig
    property var rootBar: null            // the ArchelonBar this window belongs to

    // What popouts and the shared layout are told about this bar (bar.js layoutConfig).
    readonly property var config: Bar.layoutConfig(barConfig)
    readonly property string barId: barConfig?.id ?? ""
    readonly property int position: Bar.position(barConfig)
    readonly property bool atBottom: position === 1
    readonly property real dpr: CompositorService.getScreenScale(modelData)
    readonly property real thickness: Bar.thickness(barConfig?.fontScale, dpr)
    readonly property var layoutInstance: ShellLayout.forConfig(modelData, barId)
    readonly property bool manualPlacement: layoutInstance?.manualPlacement ?? false

    // What other parts of the shell read off a bar window (the old DMS bar's names).
    readonly property bool isIsland: false
    readonly property bool isVertical: false
    readonly property real effectiveBarThickness: thickness
    readonly property bool barRevealed: shown
    readonly property bool revealed: shown
    readonly property bool fullscreenAutoHide: false
    readonly property var hyprlandOverviewLoader: rootBar?.hyprlandOverviewLoader ?? null
    property var controlCenterButtonRef: null
    property var clockButtonRef: null
    property var systemUpdateButtonRef: null

    // The look, for the faces (BarCell and friends): colours, fonts, sizes.
    readonly property var ui: ({
            surface: Theme.surfaceContainer,
            text: Theme.surfaceText,
            quiet: Theme.surfaceVariantText,
            accent: Theme.primary,
            warn: Theme.warning,
            danger: Theme.error,
            font: Theme.fontFamily,
            mono: Theme.monoFontFamily,
            icons: Fonts.icons,
            radius: Theme.cornerRadius,
            m: Bar.metrics(barConfig?.fontScale)
        })

    screen: modelData
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    // The old bar's namespace, so compositor rules written for it still apply.
    WlrLayershell.namespace: "dms:bar"

    anchors.top: !atBottom
    anchors.bottom: atBottom
    anchors.left: true
    anchors.right: true
    implicitHeight: thickness
    // The layout decides who reserves what; stacked bars place themselves by margins and
    // let EdgeExclusion reserve the whole band (as the old bar did).
    exclusiveZone: manualPlacement ? -1 : (layoutInstance?.exclusiveZone ?? -1)
    margins.top: manualPlacement ? layoutInstance?.margins.top ?? 0 : 0
    margins.bottom: manualPlacement ? layoutInstance?.margins.bottom ?? 0 : 0

    EdgeExclusion {
        screen: win.screen
        edge: win.layoutInstance?.edge ?? "top"
        exclusionSize: win.layoutInstance?.exclusionSize ?? 0
    }

    Component.onCompleted: {
        KeyboardFocus.registerBarWindow(win);
        SurfaceRecovery.track(win);
    }
    Component.onDestruction: {
        KeyboardFocus.unregisterBarWindow(win);
        SurfaceRecovery.untrack(win);
    }

    // ---- showing and hiding ------------------------------------------------------------

    readonly property bool autoHide: barConfig?.autoHide ?? false
    readonly property bool shown: Bar.revealed({
        visible: barConfig?.visible,
        autoHide: autoHide,
        hovered: hover.hovered || hideDelay.running,
        popoutOpen: popoutOpen,
        ipcReveal: !!SettingsData.barIpcRevealStates[barId]
    })
    onAutoHideChanged: {
        if (!autoHide)
            SettingsData.setBarIpcReveal(barId, false);
    }

    // A popout or tray menu this bar opened keeps it out while it is open.
    property bool popoutOpen: false
    function updatePopoutOpen() {
        const name = screen?.name ?? "";
        const popout = PopoutManager.currentPopoutsByScreen[name];
        const origin = popout?.sourceRegistration?.context;
        popoutOpen = !!(popout?.shouldBeVisible && (!origin || (origin.kind === "bar" && origin.barId === barId))) || !!TrayMenuManager.activeTrayMenus[name];
    }
    Connections {
        target: PopoutManager
        function onPopoutChanged() {
            win.updatePopoutOpen();
        }
    }
    Connections {
        target: TrayMenuManager
        function onActiveTrayMenusChanged() {
            win.updatePopoutOpen();
        }
    }

    // Leaving the bar hides it a moment later, not at once.
    Timer {
        id: hideDelay
        interval: 250
    }
    Connections {
        target: hover
        function onHoveredChanged() {
            if (!hover.hovered)
                hideDelay.restart();
            else
                SettingsData.setBarIpcReveal(win.barId, false);
        }
    }

    // Hidden by auto-hide, the window keeps a one-pixel strip on the screen edge to bring it back.
    mask: Region {
        item: maskItem
    }
    Item {
        id: maskItem
        readonly property bool edgeOnly: !win.shown && win.autoHide && win.barConfig?.visible !== false
        width: win.shown || edgeOnly ? parent.width : 0
        height: win.shown ? parent.height : edgeOnly ? 1 : 0
        y: win.atBottom ? parent.height - height : 0
    }

    // ---- the strip ----------------------------------------------------------------------

    HoverHandler {
        id: hover
    }

    // Each section's widgets, rebuilt only when the list itself changes.
    readonly property string _leftJson: JSON.stringify(Bar.entries(barConfig?.leftWidgets, "left"))
    readonly property string _centerJson: JSON.stringify(Bar.entries(barConfig?.centerWidgets, "center"))
    readonly property string _rightJson: JSON.stringify(Bar.entries(barConfig?.rightWidgets, "right"))

    ArchelonBarView {
        id: view
        width: parent.width
        height: win.thickness
        // Slides off the edge when hidden.
        y: win.shown ? 0 : (win.atBottom ? height : -height)
        opacity: win.shown ? 1 : 0
        Behavior on y {
            NumberAnimation {
                duration: Theme.shortDuration
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.shortDuration
            }
        }
        ui: win.ui
        transparency: win.barConfig?.transparency ?? 0.94
        leftItems: JSON.parse(win._leftJson)
        centerItems: JSON.parse(win._centerJson)
        rightItems: JSON.parse(win._rightJson)
        capture: CaptureService.recording ? "recording" : CaptureService.flash
        captureTime: CaptureService.clock(CaptureService.seconds)
        onCaptureClicked: CaptureService.activate()

        // One widget: its file from Widgets/, registered with BarWidgetService so popouts and
        // IPC can find it. `active`/`widgetEnabled` are what BarWidgetService asks an owner.
        delegate: Item {
            id: slot
            required property var modelData
            required property int index
            readonly property bool active: true
            readonly property bool widgetEnabled: true
            readonly property var widget: loader.item
            property var registration: null

            visible: !!widget && widget.shown
            implicitWidth: widget ? widget.implicitWidth : 0
            implicitHeight: win.thickness
            width: implicitWidth
            height: implicitHeight

            // How much room a left widget has up to the centre (the window title stops there).
            readonly property real room: view.leftLimit - view.leftPart.x - x

            Loader {
                id: loader
                height: parent.height
                // The widget gets its bar and slot as it is made, so nothing in it sees them unset.
                Component.onCompleted: setSource(Qt.resolvedUrl(Bar.widgetFile(slot.modelData.id)), {
                    bar: win,
                    slot: slot
                })
                onLoaded: slot.register()
                onStatusChanged: {
                    if (status === Loader.Error)
                        win.log.warn("Widget", slot.modelData.id, "failed to load");
                }
            }

            QtObject {
                id: context
                readonly property string kind: "bar"
                readonly property string barId: win.barId
                readonly property string screenName: win.screen?.name ?? ""
                readonly property var screen: win.screen
                readonly property string edge: Bar.edge(win.barConfig)
                readonly property var hostWindow: win
                readonly property string section: slot.modelData.section
                readonly property string occurrenceId: slot.modelData.key
                readonly property int occurrenceOrder: slot.index
                readonly property var surface: win
                readonly property var owner: slot
                readonly property var anchorItem: slot.widget
            }

            function register() {
                release();
                if (!widget || !win.screen?.name)
                    return;
                registration = BarWidgetService.registerWidget(modelData.id, win.screen.name, widget, "bar:" + win.barId + ":" + modelData.section + ":" + modelData.key, context);
            }
            function release() {
                BarWidgetService.releaseWidget(registration);
                registration = null;
            }
            Component.onDestruction: release()
        }
    }
    readonly property Item barView: view

    // ---- popouts ------------------------------------------------------------------------

    // A point in `item` on this screen (layer-shell windows don't know where they are).
    function screenPoint(item, x, y) {
        const p = item.mapToItem(view, x, y);
        const origin = ShellLayout.surfaceOrigin(screen, width, height, anchors, margins);
        return Qt.point(p.x + origin.x, p.y + origin.y);
    }

    // The bar widget `item` belongs to (it may be an icon inside one), else `item`.
    function widgetFor(item) {
        for (let it = item; it; it = it.parent) {
            if (it.slot !== undefined && it.bar === win)
                return it;
        }
        return item;
    }

    // Where a popout opened from `item` goes: under it, the bar's thickness plus a small gap
    // from the edge (ShellLayout.popupTrigger). The same shape SurfaceContext.popupAnchor
    // returns, which BarWidgetService and the popouts expect.
    // `exact` anchors to `item` itself (a tray icon) rather than its whole widget.
    function popupAnchor(item, section, exact) {
        const target = (exact ? item : widgetFor(item)) ?? view.centerPart;
        const point = screenPoint(target, 0, 0);
        SettingsData.recordBarInteraction(screen, barId);
        return {
            trigger: SettingsData.getPopupTriggerPosition(point, screen, thickness, target.width, 0, position, config),
            screen: screen,
            section: section || target.section || "center",
            position: position,
            thickness: thickness,
            spacing: 0,
            config: config
        };
    }

    function positionPopout(popout, item, section, exact) {
        if (!popout?.setTriggerPosition)
            return false;
        const anchor = popupAnchor(item, section, exact);
        const t = anchor.trigger;
        popout.setTriggerPosition(t.x, t.y, t.width, anchor.section, screen, position, thickness, 0, config, item);
        if (popout.setBarContext)
            popout.setBarContext(position, 0);
        return true;
    }

    // A popout about to open from this bar: bring the bar out first.
    function ensureVisible(item) {
        if (autoHide)
            hideDelay.restart();
    }

    // Open one of the shell's popouts (a PopoutService loader) anchored under `item`, the way
    // the old bar widgets did. spec: {loader, item, section, triggerSource, screenTrigger,
    // prepare(popout), after(popout)}. A loader that isn't ready yet opens when it is.
    property var pendingOpen: null
    function openPopout(spec) {
        const loader = spec?.loader;
        if (!loader)
            return false;
        ensureVisible(spec.item);
        loader.active = true;
        if (!loader.item) {
            pendingOpen = spec;
            return false;
        }
        return finishOpen(spec, loader.item);
    }
    Connections {
        target: win.pendingOpen?.loader ?? null
        // PopoutService's loaders are Loaders or LazyLoaders; both say when `item` arrives.
        function onItemChanged() {
            const spec = win.pendingOpen;
            if (!spec?.loader?.item)
                return;
            win.pendingOpen = null;
            win.finishOpen(spec, spec.loader.item);
        }
    }
    function finishOpen(spec, popout) {
        if (spec.screenTrigger && "triggerScreen" in popout)
            popout.triggerScreen = screen;
        if (spec.item)
            positionPopout(popout, spec.item, spec.section);
        if (typeof popout.prepareForTrigger === "function")
            popout.prepareForTrigger(spec.triggerSource, "click");
        if (spec.prepare)
            spec.prepare(popout);
        PopoutManager.requestPopout(popout, undefined, spec.triggerSource);
        if (spec.after)
            spec.after(popout);
        return true;
    }

    // The control centre under `item`, maybe straight on one of its parts ("wifi",
    // "bluetooth", "audioOutput": ControlCenter/utils/sections.js).
    function openControlCenter(item, section, part) {
        return openPopout({
            loader: PopoutService.controlCenterLoader,
            item: item,
            section: section,
            triggerSource: "controlCenter" + (part ? ":" + part : ""),
            screenTrigger: true,
            prepare: popout => {
                // The control centre may not have parts to open on; then it just opens.
                if (part && "pendingSection" in popout)
                    popout.pendingSection = part;
            },
            after: popout => {
                if (part && popout.shouldBeVisible && "expandedSection" in popout)
                    popout.expandedSection = part;
                if (popout.shouldBeVisible && NetworkService.wifiEnabled)
                    NetworkService.scanWifi();
            }
        });
    }

    // ---- what IPC and others call on a bar window ---------------------------------------

    // This window's widget with that id (the first, left to right), if it has one.
    function widgetForType(widgetId) {
        return BarWidgetService.resolveWidget(widgetId, {
            screenName: screen?.name,
            barId: barId,
            kind: "bar"
        }, true)?.item ?? null;
    }

    function triggerControlCenter() {
        const button = widgetForType("controlCenterButton");
        if (button) {
            button.triggerPopout();
            return;
        }
        openControlCenter(view.rightPart, "right", "");
    }

    function triggerSystemUpdate() {
        const button = widgetForType("systemUpdate");
        if (button) {
            button.triggerPopout();
            return;
        }
        openPopout({
            loader: PopoutService.systemUpdateLoader,
            item: view.rightPart,
            section: "right",
            triggerSource: "systemUpdate"
        });
    }

    // Today goes under the clock, or the part of the bar asked for.
    function positionDash(popout, where) {
        const clock = widgetForType("clock");
        const section = where === "left" || where === "right" || where === "center" ? where : (clock?.slot?.modelData.section ?? "center");
        const item = clock && (!where || where === clock.slot?.modelData.section) ? clock : section === "left" ? view.leftPart : section === "right" ? view.rightPart : view.centerPart;
        if (!positionPopout(popout, item, section))
            popout.triggerScreen = screen;
        return section;
    }

    function triggerDashTab(tabId, where) {
        const loader = PopoutService.dankDashPopoutLoader;
        if (!loader)
            return false;
        loader.active = true;
        if (!loader.item)
            return false;
        ensureVisible(null);
        if ("triggerScreen" in loader.item)
            loader.item.triggerScreen = screen;
        const section = positionDash(loader.item, where);
        loader.item.requestTab?.(tabId);
        PopoutManager.requestPopout(loader.item, undefined, barId + "-" + section + "-" + tabId);
        return true;
    }

    // The old dashboard's wallpaper tab: wallpapers are in Settings › Appearance now.
    function triggerWallpaperBrowser() {
        PopoutService.openSettingsWithTab("appearance");
    }

    // Blur is off in the Agent look; the bar keeps no blur region (BarPill calls these).
    function registerBlurWidget(item) {
    }
    function unregisterBlurWidget(item) {
    }

    // Whether a screen point is over the shown bar (PopoutManager.cursorOverBar).
    function containsGlobalPoint(gx, gy, padding) {
        if (!shown)
            return false;
        const pad = padding !== undefined ? padding : 16;
        const origin = screenPoint(view, 0, 0);
        return gx >= origin.x - pad && gx < origin.x + view.width + pad && gy >= origin.y - pad && gy < origin.y + view.height + pad;
    }
}
