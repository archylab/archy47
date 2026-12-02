// `archelon-shell ipc call notifications ...`: open, close or toggle the centre (Super + N), Do not
// disturb, clear and dismiss. Same calls and replies as before, so binds and scripts keep
// working. Without a bar button to hang from, the centre opens at the bar's right end on
// the focused screen.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services

Item {
    id: root

    function centre() {
        const loader = PopoutService.notificationCenterLoader;
        if (!PopoutService.notificationCenterPopout && loader)
            loader.active = true;
        return PopoutService.notificationCenterPopout;
    }

    // Place the centre as if its bar button sat at the right end of the main bar.
    function place(popout) {
        const screen = CompositorService.getFocusedScreen() ?? Quickshell.screens[0] ?? null;
        if (!screen)
            return;
        const bar = SettingsData.getPrimaryBarConfig();
        const pos = bar?.position ?? SettingsData.Position.Top;
        const thick = Theme.barThickness(bar?.innerPadding ?? SettingsData.barInnerPaddingDefault, 1);
        const spacing = bar?.spacing ?? 4;
        const edge = thick + spacing;
        let x = screen.width, y = edge;
        if (pos === SettingsData.Position.Bottom)
            y = screen.height - edge;
        else if (pos === SettingsData.Position.Left)
            [x, y] = [edge, 0];
        else if (pos === SettingsData.Position.Right)
            [x, y] = [screen.width - edge, 0];
        popout.triggerScreen = screen;
        popout.setTriggerPosition(x, y, 0, "right", screen, pos, thick, spacing, bar);
    }

    function open() {
        const c = centre();
        if (!c)
            return false;
        if (!c.shouldBeVisible)
            place(c);
        c.notificationHistoryVisible = true;
        return true;
    }

    IpcHandler {
        target: "notifications"

        function open(): string {
            root.open();
            return "NOTIFICATION_MODAL_OPEN_SUCCESS";
        }

        function close(): string {
            if (PopoutService.notificationCenterPopout)
                PopoutService.notificationCenterPopout.notificationHistoryVisible = false;
            return "NOTIFICATION_MODAL_CLOSE_SUCCESS";
        }

        function toggle(): string {
            const c = PopoutService.notificationCenterPopout;
            if (c?.shouldBeVisible)
                c.notificationHistoryVisible = false;
            else
                root.open();
            return "NOTIFICATION_MODAL_TOGGLE_SUCCESS";
        }

        function toggleDoNotDisturb(): string {
            SessionData.setDoNotDisturb(!SessionData.doNotDisturb);
            return "NOTIFICATION_MODAL_TOGGLE_DND_SUCCESS";
        }

        function enableDoNotDisturbFor(minutes: int): string {
            if (minutes <= 0)
                return "ERROR: minutes must be > 0";
            SessionData.setDoNotDisturb(true, minutes);
            return "NOTIFICATION_MODAL_DND_SET_FOR_" + minutes + "_SUCCESS";
        }

        function enableDoNotDisturbUntil(timestampMs: string): string {
            const ts = Number(timestampMs);
            if (!ts || ts <= Date.now())
                return "ERROR: timestamp must be a future epoch ms";
            SessionData.setDoNotDisturbUntilTimestamp(ts);
            return "NOTIFICATION_MODAL_DND_SET_UNTIL_SUCCESS";
        }

        function enableDoNotDisturbIndefinitely(): string {
            SessionData.setDoNotDisturb(true, 0);
            return "NOTIFICATION_MODAL_DND_INDEFINITE_SUCCESS";
        }

        function enableDoNotDisturbUntilTomorrowMorning(): string {
            const now = new Date();
            const target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 8, 0, 0, 0);
            SessionData.setDoNotDisturbUntilTimestamp(target.getTime());
            return "NOTIFICATION_MODAL_DND_UNTIL_TOMORROW_SUCCESS";
        }

        function disableDoNotDisturb(): string {
            SessionData.setDoNotDisturb(false);
            return "NOTIFICATION_MODAL_DND_DISABLE_SUCCESS";
        }

        function getDoNotDisturb(): bool {
            return SessionData.doNotDisturb;
        }

        function getDoNotDisturbUntil(): string {
            return String(SessionData.doNotDisturbUntil);
        }

        function clearAll(): string {
            NotificationService.clearAllNotifications();
            return "NOTIFICATION_MODAL_CLEAR_ALL_SUCCESS";
        }

        function dismissAllPopups(): string {
            NotificationService.dismissAllPopups();
            return "NOTIFICATION_MODAL_DISMISS_ALL_POPUPS_SUCCESS";
        }

        function dismiss(): string {
            NotificationService.dismissLastNotification();
            return "NOTIFICATION_DISMISS_SUCCESS";
        }

        function invokeLast(): string {
            if (!NotificationService.invokeLastNotification())
                return "NOTIFICATION_INVOKE_NO_ACTION";
            return "NOTIFICATION_INVOKE_SUCCESS";
        }
    }
}
