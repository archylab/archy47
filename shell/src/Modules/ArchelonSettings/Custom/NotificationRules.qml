// Notifications › Rules: what happens to particular notifications (mute an app's popups,
// hide them, let them through Do not disturb, change their priority). Click a rule to
// change it. A notification's right-click "Rule…" arrives here as
// SettingsData.pendingNotificationRule and opens as a new rule. SettingsData.notificationRules
// + addNotificationRule / updateNotificationRule / removeNotificationRule /
// resetNotificationRules, NotificationService.formatRuleRemaining for timed mutes.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.Services
import "parts"
import "parts/Memo.js" as Memo

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property var rules: SettingsData.notificationRules || []
    property int openIndex: Memo.get("NotificationRules.open", -1)
    property int armed: -1

    readonly property var fields: [["appName", "App"], ["desktopEntry", "App id"], ["summary", "Title"], ["body", "Text"]]
    readonly property var matchTypes: [["contains", "Contains"], ["exact", "Is exactly"], ["regex", "Pattern"]]
    readonly property var actions: [["default", "Show normally"], ["mute", "No popup"], ["popup_only", "Popup, not kept"],
                                    ["no_history", "Don't keep"], ["ignore", "Drop it"]]
    readonly property var urgencies: [["default", "As sent"], ["low", "Low"], ["normal", "Normal"], ["critical", "Urgent"]]

    function label(opts, v, fallback) { const o = opts.find(x => x[0] === v); return o ? o[1] : fallback; }
    function toggle(i) { openIndex = Memo.put("NotificationRules.open", openIndex === i ? -1 : i); armed = -1; }
    function set(i, key, value) { SettingsData.updateNotificationRuleField(i, key, value); }
    function summary(r) {
        const parts = [];
        if (r.enabled === false)
            parts.push("Off");
        const a = r.action || "default";
        if (a !== "default")
            parts.push(label(actions, a, a));
        if ((r.urgency || "default") !== "default")
            parts.push(label(urgencies, r.urgency, r.urgency) + " priority");
        if (r.bypassDnd === true)
            parts.push("Through Do not disturb");
        if (r.expiresAt && r.expiresAt > NotificationService.notificationRuleNowMs) {
            const left = NotificationService.formatRuleRemaining(r.expiresAt);
            if (left)
                parts.push("for " + left);
        } else if (r.expiresAt && SettingsData.isNotificationRuleExpired(r, NotificationService.notificationRuleNowMs)) {
            parts.push("Ended");
        }
        return parts.length ? parts.join(" · ") : "Does nothing yet";
    }
    function title(r) {
        if (!r.pattern)
            return "Every notification";
        return label(fields, r.field || "appName", "App") + " " + label(matchTypes, r.matchType || "contains", "").toLowerCase() + " “" + r.pattern + "”";
    }
    function addRule(draft) {
        const at = rules.length;
        openIndex = Memo.put("NotificationRules.open", at);
        SettingsData.addNotificationRule(draft || {});
    }

    // A rule asked for from a notification's menu.
    function takePending() {
        const draft = SettingsData.pendingNotificationRule;
        if (!draft)
            return;
        SettingsData.pendingNotificationRule = null;
        addRule(draft);
    }
    Component.onCompleted: Qt.callLater(takePending)
    Connections {
        target: SettingsData
        function onPendingNotificationRuleChanged() { Qt.callLater(list.takePending); }
    }

    Repeater {
        model: list.rules
        Column {
            id: rl
            required property var modelData
            required property int index
            readonly property bool open: list.openIndex === index
            readonly property string action: modelData.action || "default"
            width: list.width

            Line {
                ui: list.ui
                first: rl.index === 0
                icon: rl.action === "mute" || rl.action === "ignore" ? "notifications_off"
                    : rl.modelData.bypassDnd ? "notifications_active" : "notifications"
                title: list.title(rl.modelData)
                detail: list.summary(rl.modelData)
                active: rl.modelData.enabled !== false
                buttons: [{ icon: rl.open ? "expand_less" : "expand_more", key: "more" }]
                onClicked: list.toggle(rl.index)
                onPressed: list.toggle(rl.index)
            }
            Column {
                visible: rl.open
                width: parent.width
                Option {
                    ui: list.ui
                    indent: 54
                    label: "Notifications whose"
                    Segments {
                        ui: list.ui
                        options: list.fields
                        value: rl.modelData.field || "appName"
                        onChosen: v => list.set(rl.index, "field", v)
                    }
                }
                Option {
                    ui: list.ui
                    indent: 54
                    label: ""
                    Row {
                        spacing: 8
                        Segments {
                            anchors.verticalCenter: parent.verticalCenter
                            ui: list.ui
                            options: list.matchTypes
                            value: rl.modelData.matchType || "contains"
                            onChosen: v => list.set(rl.index, "matchType", v)
                        }
                        Field {
                            ui: list.ui
                            width: 200
                            mono: (rl.modelData.matchType || "") === "regex"
                            text: rl.modelData.pattern || ""
                            placeholder: "e.g. Discord"
                            commitOnBlur: true
                            onAccepted: t => { if (t !== (rl.modelData.pattern || "")) list.set(rl.index, "pattern", t); }
                        }
                    }
                }
                Choices {
                    ui: list.ui
                    indent: 54
                    label: "What happens"
                    options: list.actions
                    value: rl.action
                    onChosen: v => list.set(rl.index, "action", v)
                }
                Option {
                    ui: list.ui
                    indent: 54
                    label: "Priority"
                    Segments {
                        ui: list.ui
                        options: list.urgencies
                        value: rl.modelData.urgency || "default"
                        onChosen: v => list.set(rl.index, "urgency", v)
                    }
                }
                Option {
                    ui: list.ui
                    indent: 54
                    label: "Show during Do not disturb"
                    Toggle {
                        ui: list.ui
                        checked: rl.modelData.bypassDnd === true
                        onToggled: on => list.set(rl.index, "bypassDnd", on)
                    }
                }
                Option {
                    visible: !!rl.modelData.expiresAt
                    ui: list.ui
                    indent: 54
                    label: "Only for a while"
                    detail: "Set from the notification's menu"
                    Pill {
                        ui: list.ui
                        label: "Keep it"
                        onClicked: list.set(rl.index, "expiresAt", 0)
                    }
                }
                Option {
                    ui: list.ui
                    indent: 54
                    label: list.armed === rl.index ? "Press again to remove the rule" : "Rule is on"
                    Row {
                        spacing: 10
                        Toggle {
                            anchors.verticalCenter: parent.verticalCenter
                            ui: list.ui
                            checked: rl.modelData.enabled !== false
                            onToggled: on => list.set(rl.index, "enabled", on)
                        }
                        Pill {
                            ui: list.ui
                            label: "Remove"
                            danger: true
                            onClicked: {
                                if (list.armed !== rl.index)
                                    return list.armed = rl.index;
                                Memo.put("NotificationRules.open", -1);
                                SettingsData.removeNotificationRule(rl.index);
                            }
                        }
                    }
                }
            }
        }
    }
    Note {
        visible: list.rules.length === 0
        ui: list.ui
        text: "No rules. Right-click a notification to mute its app, or add one here."
    }
    Line {
        ui: list.ui
        icon: "add"
        title: "Add a rule"
        onClicked: list.addRule({})
    }
    Line {
        visible: JSON.stringify(list.rules) !== JSON.stringify(SettingsData.getDefaultNotificationRules())
        ui: list.ui
        icon: "restart_alt"
        title: "Remove all rules"
        detail: list.armed === -2 ? "Press again to remove them all" : ""
        onClicked: {
            if (list.armed !== -2)
                return list.armed = -2;
            Memo.put("NotificationRules.open", -1);
            SettingsData.resetNotificationRules();
        }
    }
}
