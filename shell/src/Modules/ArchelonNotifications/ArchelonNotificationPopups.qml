// Archelon notification popups on one screen (DMSShell makes one per screen): new
// notifications as cards in the corner Settings picks, stacked by app. The notification
// server, Do not disturb, rules, timeouts and the queue are Services/NotificationService.qml;
// this only shows what it says is visible.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs.Common
import qs.Services
import qs.DCommon.Common
import "notif.js" as N

PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    // The wrappers this screen shows, oldest first. New ones land only on the focused
    // screen when "Only on the screen you're using" is on (the service decides that).
    property var shown: []
    property var openStacks: ({})      // stack key -> the whole stack is laid out
    readonly property var stacks: N.stacks(shown.filter(w => w).map(w => ({ key: NotificationService.getGroupKey(w), w: w })))
    // key -> stack, for the delegates; the ListModel below holds only the keys so the
    // ListView animates just the stacks that come and go.
    readonly property var stackMap: {
        const m = {};
        for (const st of stacks)
            m[st.key] = st;
        return m;
    }
    ListModel { id: keys }
    onStacksChanged: {
        const old = [];
        for (let i = 0; i < keys.count; i++)
            old.push(keys.get(i).key);
        for (const o of N.plan(old, stacks.map(st => st.key))) {
            if (o.op === "remove")
                keys.remove(o.at, 1);
            else if (o.op === "move")
                keys.move(o.from, o.to, 1);
            else
                keys.insert(o.at, { key: o.key });
        }
    }

    function sync() {
        shown = N.sync(shown, NotificationService.visibleNotifications.filter(w => w && w.popup),
                       NotificationService.isFocusedScreen(win.screen));
    }
    Connections {
        target: NotificationService
        function onVisibleNotificationsChanged() { win.sync(); }
    }
    Component.onCompleted: sync()

    readonly property var where: N.spot(SettingsData.notificationPopupPosition)
    readonly property bool fromBottom: where.v === 1
    readonly property int gap: 10
    readonly property real cardWidth: Math.min(380, (screen ? screen.width : 1920) - gap * 2)
    readonly property int ms: SettingsData.notificationAnimationDuration
    readonly property bool anyUrgent: shown.some(w => w?.urgency === NotificationUrgency.Critical)
    readonly property bool anyReply: shown.some(w => w?.notification?.hasInlineReply)

    // The Agent look, from Theme and the user's surface settings.
    readonly property var ui: ({
        surface: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, SettingsData.popupTransparency),
        text: Theme.surfaceText, quiet: Theme.surfaceVariantText, accent: Theme.primary, danger: Theme.error,
        line: SettingsData.blurBorderEnabled ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, SettingsData.blurBorderOpacity) : "transparent",
        hair: Qt.rgba(Theme.surfaceText.r, Theme.surfaceText.g, Theme.surfaceText.b, 0.1),
        font: Theme.fontFamily, icons: Fonts.icons, radius: Theme.cornerRadius, ms: SettingsData.animationDuration
    })

    // Stay up a moment after the last card goes, so it can fade out.
    visible: shown.length > 0 || linger.running
    Timer { id: linger; interval: win.ms + 50 }
    onShownChanged: if (shown.length === 0) linger.restart()
    color: "transparent"
    WlrLayershell.namespace: "archelon:notifications"
    WlrLayershell.layer: SettingsData.notificationOverlayEnabled || anyUrgent ? WlrLayer.Overlay : WlrLayer.Top
    // Keys only for an inline reply, and only once its field is clicked.
    WlrLayershell.keyboardFocus: anyReply ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    // Stay clear of the bar and other reserved edges, reserve nothing ourselves.
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0

    anchors.top: where.v !== 1
    anchors.bottom: where.v === 1
    anchors.left: where.h === -1
    anchors.right: where.h === 1
    margins.top: gap
    margins.bottom: gap
    margins.left: gap
    margins.right: gap
    implicitWidth: cardWidth
    // Room for the tallest the stack can get, so cards never jump while it grows.
    implicitHeight: Math.max(1, Math.min((screen ? screen.height : 1080) - gap * 4, list.contentHeight + 8))

    // Only the cards take clicks; the rest of the window lets them through.
    mask: Region { item: list.contentItem }

    function iconUrl(w) {
        const name = NotificationService.notificationAppIcon(w.appIcon, w.desktopEntry);
        if (!name || /^(material|svg|unicode|image):/.test(name))
            return "";
        if (name.startsWith("/"))
            return "file://" + name;
        if (name.indexOf("://") > 0)
            return name;
        return Paths.resolveIconPath(name);
    }
    function actionsOf(w) {
        return (w.actions || []).filter(a => a.text).map(a => ({ id: a.identifier, text: a.text }));
    }
    // Out of the corner; it stays in the centre.
    function dismiss(w) {
        if (w.timer)
            w.timer.stop();
        w.popup = false;
    }
    function invoke(w, id) {
        const a = (w.actions || []).find(x => x.identifier === id);
        if (a?.invoke)
            a.invoke();
        dismiss(w);
    }
    function closeStack(stack) {
        for (const it of stack.items) {
            if (it.w.timer)
                it.w.timer.stop();
            it.w.popup = false;
        }
    }
    function pause(stack, paused) {
        for (const it of stack.items) {
            if (!it.w.timer || !it.w.popup)
                continue;
            if (paused)
                it.w.timer.stop();
            else if (it.w.timer.interval > 0)
                it.w.timer.restart();
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        interactive: false
        spacing: 8
        verticalLayoutDirection: win.fromBottom ? ListView.BottomToTop : ListView.TopToBottom
        model: keys
        // A new stack slides in from its edge; others move over calmly.
        add: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: win.ms }
            NumberAnimation { property: "x"; from: win.where.h === -1 ? -24 : (win.where.h === 1 ? 24 : 0); to: 0; duration: win.ms; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: win.ms }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: win.ms; easing.type: Easing.OutCubic }
        }

        delegate: Column {
            id: stack
            required property string key
            // The last stack seen under this key: it stays put while the card fades out.
            property var modelData: ({ key: key, items: [] })
            readonly property var live: win.stackMap[key]
            onLiveChanged: if (live) modelData = live
            Component.onCompleted: if (live) modelData = live
            readonly property bool open: !!win.openStacks[key]
            readonly property var rest: open ? modelData.items.slice(1) : []
            width: win.cardWidth
            spacing: 6

            Repeater {
                model: stack.modelData.items.length ? [stack.modelData.items[0]].concat(stack.rest) : []
                delegate: Card {
                    required property var modelData
                    required property int index
                    w: modelData.w
                    count: index === 0 ? stack.modelData.items.length : 1
                    stackOpen: stack.open
                    onStackClicked: {
                        const o = Object.assign({}, win.openStacks);
                        o[stack.modelData.key] = !stack.open;
                        win.openStacks = o;
                    }
                    onHoveredChanged: win.pause(stack.modelData, hovered || replying)
                    // The top card's close puts the whole stack away, unless it's laid out.
                    onClosed: index === 0 && !stack.open ? win.closeStack(stack.modelData) : win.dismiss(w)
                }
            }
        }
    }

    // One live card, wired to its wrapper.
    component Card: NotificationCardView {
        id: liveCard
        property var w
        width: win.cardWidth
        ui: win.ui
        summarySize: SettingsData.notificationSummaryFontSize > 0 ? SettingsData.notificationSummaryFontSize : 13
        bodySize: SettingsData.notificationBodyFontSize > 0 ? SettingsData.notificationBodyFontSize : 13
        compact: SettingsData.notificationCompactMode
        privacy: SettingsData.notificationPopupPrivacyMode
        layered: SettingsData.notificationForegroundLayers
        app: w?.appName ?? ""
        appIcon: w ? win.iconUrl(w) : ""
        image: w?.hasDisplayImage ? w.cleanImage : ""
        summary: w?.summary ?? ""
        body: N.richBody(w?.htmlBody ?? "")
        time: w?.timeStr ?? ""
        urgency: w?.urgency ?? 1
        actions: w ? win.actionsOf(w).filter(a => a.id !== "default" || !SettingsData.notificationPopupBodyInvokesAction) : []
        canReply: !!w?.notification?.hasInlineReply
        replyHint: w?.notification?.inlineReplyPlaceholder || "Reply"
        progress: -1
        onAction: id => win.invoke(w, id)
        onReplied: text => {
            w.notification?.sendInlineReply(text);
            win.dismiss(w);
        }
        onClicked: {
            // "Clicking a notification opens it": its default action; otherwise the
            // click shows the whole body.
            const acts = w?.actions || [];
            if (SettingsData.notificationPopupBodyInvokesAction && acts.length) {
                const a = acts.find(x => x.identifier === "default") || acts[0];
                a.invoke();
                NotificationService.dismissNotification(w);
                return;
            }
            liveCard.expanded = !liveCard.expanded;
        }

        // "Show time left": a hairline that runs down with the timer.
        readonly property bool timed: SettingsData.notificationShowTimeoutBar && (w?.timer?.interval ?? 0) > 0
        NumberAnimation on progress {
            running: liveCard.timed && (liveCard.w?.timer?.running ?? false)
            from: 1; to: 0
            duration: liveCard.w?.timer?.interval ?? 0
        }
        onTimedChanged: if (!timed) progress = -1
    }
}
