// For how long: Do not disturb (the notifications widget's right click) or Keep awake (the
// idle inhibitor's). Replaces Modules/DBar/Popouts/DurationPopout. DMSShell creates it in
// `durationPopoutLoader`; the bar opens it with triggerSource "dndDuration" or
// "idleInhibit" (prepareForTrigger).
import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.Services
import qs.Widgets
import "popouts.js" as P

DPopout {
    id: root

    property var triggerScreen: null
    property string triggerSource: "dndDuration"
    readonly property bool idle: triggerSource === "idleInhibit"

    layerNamespace: "archelon:duration"
    popupWidth: 280
    popupHeight: contentLoader.item ? contentLoader.item.implicitHeight : 300
    triggerWidth: 40
    positioning: ""
    screen: triggerScreen
    shouldBeVisible: false
    contentHandlesKeys: true

    function prepareForTrigger(source) {
        triggerSource = source || "dndDuration";
    }

    onBackgroundClicked: close()
    onShouldBeVisibleChanged: {
        if (shouldBeVisible) {
            now = Date.now();
            Qt.callLater(() => contentLoader.item?.forceActiveFocus());
        }
    }

    property real now: Date.now()
    Timer {
        interval: 15000
        repeat: true
        running: root.shouldBeVisible
        onTriggered: root.now = Date.now()
    }

    readonly property var ui: ({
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

    readonly property bool active: idle ? SessionService.idleInhibited : SessionData.doNotDisturb
    readonly property real until: idle ? SessionData.idleInhibitedUntil : SessionData.doNotDisturbUntil
    readonly property string status: {
        if (!active)
            return "Off";
        if (!(until > 0))
            return "On until you turn it off";
        const left = P.duration((until - now) / 1000);
        return "On until " + Qt.formatTime(new Date(until), SettingsData.use24HourClock ? "HH:mm" : "h:mm AP") + (left ? " · " + left + " left" : "");
    }
    readonly property var options: P.durationOptions(idle ? "idle" : "dnd")

    function pick(index) {
        const o = options[index];
        if (!o)
            return;
        const minutes = o.minutes < 0 ? P.minutesUntilMorning(new Date()) : o.minutes;
        if (idle)
            SessionService.enableIdleInhibit(minutes);
        else
            SessionData.setDoNotDisturb(true, minutes);
        close();
    }
    function turnOff() {
        if (idle)
            SessionService.disableIdleInhibit();
        else
            SessionData.setDoNotDisturb(false);
        close();
    }

    content: Component {
        DurationView {
            ui: root.ui
            title: root.idle ? "Keep awake" : "Do not disturb"
            icon: root.idle ? "coffee" : (root.active ? "do_not_disturb_on" : "do_not_disturb_off")
            active: root.active
            status: root.status
            options: root.options
            onPicked: index => root.pick(index)
            onTurnOff: root.turnOff()
            onCloseRequested: root.close()
        }
    }
}
