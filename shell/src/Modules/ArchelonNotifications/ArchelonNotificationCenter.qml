// Archelon's notification centre: a popout under the bar's bell (PopoutService
// .toggleNotificationCenter / openNotificationCenter / closeNotificationCenter, and the
// `notifications` IPC). Everything kept, grouped by app, with Do not disturb at the top.
// The list comes from Services/NotificationService.qml: live notifications (they can still
// be acted on) and the saved history.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Common
import "notif.js" as N
import "../../Common/Format.js" as Format

DPopout {
    id: root

    layerNamespace: "archelon:notification-centre"
    contentHandlesKeys: true
    positioning: ""
    popupWidth: 420
    popupHeight: Math.max(160, Math.round(contentLoader.item?.implicitHeight ?? 400))
    screen: triggerScreen

    // What PopoutService, the bar and PopoutManager expect of the centre.
    property var triggerScreen: null
    property bool notificationHistoryVisible: false

    function toggle() {
        notificationHistoryVisible = !notificationHistoryVisible;
    }
    onNotificationHistoryVisibleChanged: notificationHistoryVisible ? open() : close()
    onBackgroundClicked: notificationHistoryVisible = false
    onOpened: Qt.callLater(() => contentLoader.item?.forceActiveFocus())

    // Opening it counts as reading: no popups meanwhile, the bell's dot clears.
    onShouldBeVisibleChanged: {
        notificationHistoryVisible = shouldBeVisible;
        if (shouldBeVisible)
            NotificationService.onOverlayOpen();
        else
            NotificationService.onOverlayClose();
    }

    // "Now" for the times beside each notification, ticking while it's open.
    property real now: Date.now()
    Timer {
        interval: 30000
        repeat: true
        running: root.shouldBeVisible
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    function iconUrl(icon, desktopEntry) {
        const name = NotificationService.notificationAppIcon(icon, desktopEntry);
        if (!name || /^(material|svg|unicode|image):/.test(name))
            return "";
        if (name.startsWith("/"))
            return "file://" + name;
        if (name.indexOf("://") > 0)
            return name;
        return Paths.resolveIconPath(name);
    }

    // Live wrappers, keyed by "<source id>@<time>" so the view's items find their way back.
    readonly property var liveByKey: {
        const m = {};
        for (const w of NotificationService.notifications) {
            if (w?.notification)
                m[w.notification.id + "@" + w.time.getTime()] = w;
        }
        return m;
    }
    readonly property var groups: {
        if (!shouldBeVisible && !contentLoader.item)
            return [];
        const live = NotificationService.notifications.filter(w => w?.notification).map(w => ({
            source: String(w.notification.id), time: w.time.getTime(), app: w.appName,
            key: NotificationService.getGroupKey(w), appIcon: w.appIcon, desktopEntry: w.desktopEntry,
            image: w.hasDisplayImage ? w.cleanImage : "", summary: w.summary, body: w.htmlBody, urgency: w.urgency,
            actions: (w.actions || []).filter(a => a.text).map(a => ({ id: a.identifier, text: a.text })),
            canReply: !!w.notification.hasInlineReply
        }));
        const history = SettingsData.notificationHistoryEnabled ? NotificationService.historyList : [];
        return N.centre(live, history).map(g => Object.assign({}, g, {
            items: g.items.map(i => Object.assign({}, i, {
                timeText: N.ago(i.time, root.now, SettingsData.use24HourClock),
                richBody: N.richBody(i.body),
                appIconUrl: root.iconUrl(i.appIcon, i.desktopEntry || ""),
                imageUrl: i.image || ""
            }))
        }));
    }

    function wrapperOf(item) {
        return item.live ? liveByKey[item.source + "@" + item.time] ?? null : null;
    }
    function historyIdOf(item) {
        if (item.id)
            return item.id;
        const h = NotificationService.historyList.find(e => e.sourceNotificationId === item.source && e.timestamp === item.time);
        return h ? h.id : "";
    }
    function dismiss(item) {
        const w = wrapperOf(item);
        if (w)
            NotificationService.permanentlyDismissNotification(w);
        const id = historyIdOf(item);
        if (id)
            NotificationService.removeFromHistory(id);
    }

    content: Component {
        NotificationCenterView {
            ui: ({
                surface: Theme.surfaceContainer, text: Theme.surfaceText, quiet: Theme.surfaceVariantText,
                accent: Theme.primary, danger: Theme.error,
                line: SettingsData.blurBorderEnabled ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, SettingsData.blurBorderOpacity) : "transparent",
                hair: Qt.rgba(Theme.surfaceText.r, Theme.surfaceText.g, Theme.surfaceText.b, 0.1),
                font: Theme.fontFamily, icons: Fonts.icons, radius: Theme.cornerRadius, ms: SettingsData.animationDuration
            })
            summarySize: SettingsData.notificationSummaryFontSize > 0 ? SettingsData.notificationSummaryFontSize : 13
            bodySize: SettingsData.notificationBodyFontSize > 0 ? SettingsData.notificationBodyFontSize : 13
            maxHeight: Math.min(720, (root.screen?.height ?? 1080) * 0.8)
            groups: root.groups
            dnd: SessionData.doNotDisturb
            dndStatus: SessionData.doNotDisturbUntil > 0 ? "until " + Format.formatUntil(SessionData.doNotDisturbUntil, SettingsData.use24HourClock) : ""

            onClose: root.notificationHistoryVisible = false
            onSetDnd: on => SessionData.setDoNotDisturb(on)
            onDismiss: item => root.dismiss(item)
            onClearGroup: key => {
                const g = root.groups.find(x => x.key === key);
                for (const item of g ? g.items : [])
                    root.dismiss(item);
            }
            onClearAll: {
                NotificationService.clearAllNotifications();
                NotificationService.clearHistory();
            }
            onAction: (item, id) => {
                const w = root.wrapperOf(item);
                const a = (w?.actions || []).find(x => x.identifier === id);
                if (!a)
                    return;
                a.invoke();
                NotificationService.dismissNotification(w);
                root.notificationHistoryVisible = false;
            }
            onReplied: (item, text) => {
                const w = root.wrapperOf(item);
                w?.notification?.sendInlineReply(text);
                if (w)
                    NotificationService.dismissNotification(w);
            }
            onOpenSettings: {
                root.notificationHistoryVisible = false;
                PopoutService.openSettingsWithTab("notifications");
            }
        }
    }
}
