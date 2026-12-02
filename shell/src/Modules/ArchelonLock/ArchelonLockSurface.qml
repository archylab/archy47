// What one screen's lock surface shows, and the keys it takes. ArchelonLock.qml loads
// this into each WlSessionLockSurface and hands it the session lock and the shared Pam.
// This file takes the password keys, submits them to Pam, sends logind "the locker is
// ready", and fills ArchelonLockView.qml (the look) from the shell's services. It has no
// way to unlock: only Pam.unlockRequested does that, in ArchelonLock.qml. If the view
// breaks, the keys still go to Pam; if this file breaks, ArchelonLock.qml shows a plain
// password prompt instead.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.Modules.WidgetKit
import "../../Common/KeyUtils.js" as KeyUtils
import "../../DCommon/Common/LayoutCodes.js" as LayoutCodes

FocusScope {
    id: root

    readonly property var log: Log.scoped("ArchelonLock")

    // Set by ArchelonLock.qml.
    property WlSessionLock lock: null
    property var pam: null
    property string sharedPasswordBuffer: ""
    property string screenName: ""
    property bool showUi: true          // false on screens the lock screen is turned off for
    property bool inputRevealed: false
    property bool isLocked: false
    // Settings' "Preview the lock screen": no Pam, no logind, Esc or a click closes it.
    property bool preview: false

    signal passwordEdited(string newPassword)
    signal inputRevealRequested(bool revealed)
    signal closeRequested

    property bool unlocking: false
    property string pamState: ""
    property bool lockerReadySent: false
    property bool lockerReadyArmed: false

    // ---- settings: the lock screen widgets (Settings › Lock & Login) ---------------------
    function inst(type) {
        return (SettingsData.lockScreenWidgetInstances || []).find(i => i.widgetType === type) ?? null;
    }
    function shown(i) {
        return !!i && i.enabled !== false && DesktopWidgetRegistry.showsOnScreen(i.config?.displayPreferences, screenObject);
    }
    readonly property var screenObject: Quickshell.screens.find(s => s.name === root.screenName) ?? null
    readonly property var clockInst: inst("desktopClock")
    readonly property var dateInst: inst("lockDate")
    readonly property var authCfg: inst("lockAuth")?.config ?? ({})
    readonly property var notifInst: inst("lockNotifications")
    readonly property var statusInst: inst("lockStatus")
    readonly property var powerInst: inst("lockPower")
    readonly property string profileVisibility: authCfg.profileVisibility ?? (authCfg.showProfileImage === false ? "never" : "always")
    readonly property string passwordVisibility: authCfg.passwordVisibility ?? (authCfg.showPasswordField === false ? "typing" : "always")
    readonly property bool authVisible: inputRevealed || sharedPasswordBuffer.length > 0 || (pam?.authBusy ?? false) || unlocking || pamState !== "" || (pam?.u2fPending ?? false) || feedback() !== ""
    readonly property bool showSeconds: clockInst?.config?.showDigitalSeconds ?? false
    readonly property var extraInstances: (SettingsData.lockScreenWidgetInstances || []).filter(i => !["desktopClock", "lockDate", "lockAuth", "lockNotifications", "lockStatus", "lockPower", "greeterSession"].includes(i.widgetType) && shown(i))

    // ---- what Pam says, in plain words ------------------------------------------------------
    function feedback() {
        if (!pam)
            return "";
        if (pam.u2fState === "insert" && !pam.u2fPending)
            return "Insert your security key";
        if (pam.u2fState === "waiting" && !pam.u2fPending)
            return "Touch your security key";
        if (pam.lockMessage && pam.lockMessage.length > 0)
            return pam.lockMessage;
        if (pamState === "error")
            return "Couldn't check your password. Try again.";
        if (pamState === "max")
            return "Too many tries. Wait a moment, then try again.";
        if (pamState === "fail")
            return "Wrong password. Try again.";
        if (pam.fprint.status === "disabled")
            return "";
        if (pam.fprintState === "error")
            return "The fingerprint reader isn't responding. Use your password.";
        if (pam.fprintState === "max")
            return "Too many fingerprint tries. Use your password.";
        if (pam.fprintState === "fail")
            return "Fingerprint not recognised (" + pam.fprint.tries + " of " + SettingsData.maxFprintTries + "). Try again or type your password.";
        return "";
    }
    function feedbackIsHint() {
        return !!pam && (pam.u2fState === "waiting" || pam.u2fState === "insert") && !pam.u2fPending;
    }
    function placeholder() {
        if (!pam)
            return "Password";
        if (unlocking)
            return "Unlocking…";
        if (pam.u2fPending)
            return pam.u2fState === "insert" ? "Insert your security key…" : "Touch your security key…";
        if (pam.authBusy)
            return "Checking…";
        if (pam.authPromptText !== "")
            return pam.authPromptText;
        return "Password";
    }
    readonly property bool fingerprintListening: !!pam && pam.fprint.status === "active"

    // ---- typing -------------------------------------------------------------------------
    function edit(text) {
        root.passwordEdited(text);
    }
    function clear() {
        edit("");
    }
    function insertText(value) {
        if (value.length === 0)
            return;
        edit(sharedPasswordBuffer + value);
        inputRevealRequested(true);
    }
    function submit() {
        if (!pam || unlocking || pam.authBusy || pam.u2fPending)
            return;
        pam.submitPassword();
    }
    function canStartSecurityKeyUnlock() {
        return !!pam && pam.u2f && pam.u2f.available && SettingsData.enableU2f && SettingsData.u2fMode === "or" && !pam.authBusy && !pam.u2f.active && !pam.u2fPending && !unlocking;
    }
    function triggerSecurityKeyUnlock() {
        if (!canStartSecurityKeyUnlock())
            return;
        clear();
        pam.u2f.startForAlternativeAuth();
    }
    function isPrintable(value) {
        if (value.length === 0)
            return false;
        const code = value.charCodeAt(0);
        return code >= 0x20 && code !== 0x7f;
    }
    function deleteWordBackward() {
        let t = sharedPasswordBuffer;
        let pos = t.length;
        while (pos > 0 && t.charAt(pos - 1) === " ")
            pos--;
        while (pos > 0 && t.charAt(pos - 1) !== " ")
            pos--;
        edit(t.slice(0, pos));
    }

    function handleKey(event) {
        if (preview) {
            if (event.key === Qt.Key_Escape)
                closeRequested();
            event.accepted = true;
            return;
        }
        if (!pam) {
            event.accepted = true;
            return;
        }
        pam.retryFprintOnActivity();
        armedAction = "";

        if (videoScreensaver.active) {
            if (videoScreensaver.inputEnabled)
                videoScreensaver.dismiss();
            event.accepted = true;
            return;
        }
        if (unlocking) {
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Escape) {
            if (pam.u2fPending)
                pam.cancelU2fPending();
            else {
                clear();
                inputRevealRequested(false);
            }
            event.accepted = true;
            return;
        }
        if (pam.authBusy) {
            event.accepted = true;
            return;
        }
        if ((event.modifiers & Qt.ControlModifier) && !(event.modifiers & (Qt.AltModifier | Qt.MetaModifier))) {
            if (SettingsData.lockScreenSecurityKeyShortcutEnabled && KeyUtils.eventMatchesCombo(event, SettingsData.lockScreenSecurityKeyShortcut) && canStartSecurityKeyUnlock()) {
                triggerSecurityKeyUnlock();
                event.accepted = true;
                return;
            }
            switch (event.key) {
            case Qt.Key_U:
                clear();
                break;
            case Qt.Key_W:
            case Qt.Key_Backspace:
                deleteWordBackward();
                break;
            case Qt.Key_H:
                edit(sharedPasswordBuffer.slice(0, -1));
                break;
            }
            event.accepted = true;
            return;
        }
        switch (event.key) {
        case Qt.Key_Return:
        case Qt.Key_Enter:
            submit();
            event.accepted = true;
            return;
        case Qt.Key_Backspace:
            edit(sharedPasswordBuffer.slice(0, -1));
            event.accepted = true;
            return;
        case Qt.Key_Tab:
        case Qt.Key_Backtab:
            event.accepted = true;
            return;
        }
        if (isPrintable(event.text)) {
            insertText(event.text);
            event.accepted = true;
        }
    }

    function focusInput() {
        input.forceActiveFocus();
    }

    // ---- power buttons: a second click within four seconds does it, if asked to confirm ----
    property string armedAction: ""
    readonly property var powerActions: {
        if (!shown(powerInst))
            return [];
        const wanted = SettingsData.powerMenuActions && SettingsData.powerMenuActions.length ? SettingsData.powerMenuActions : ["suspend", "reboot", "poweroff"];
        const all = [
            { id: "suspend", icon: "bedtime", label: "Sleep" },
            { id: "hibernate", icon: "downloading", label: "Hibernate" },
            { id: "reboot", icon: "restart_alt", label: "Restart" },
            { id: "poweroff", icon: "power_settings_new", label: "Shut down" }
        ];
        return all.filter(a => wanted.includes(a.id) && (a.id !== "hibernate" || SessionService.hibernateSupported));
    }
    function powerClicked(id) {
        focusInput();
        if (preview)
            return;
        if (SettingsData.powerActionConfirm && armedAction !== id && id !== "suspend") {
            armedAction = id;
            disarm.restart();
            return;
        }
        armedAction = "";
        switch (id) {
        case "suspend":
            SessionService.suspend();
            break;
        case "hibernate":
            SessionService.hibernate();
            break;
        case "reboot":
            SessionService.reboot();
            break;
        case "poweroff":
            SessionService.poweroff();
            break;
        }
    }
    Timer {
        id: disarm
        interval: 4000
        onTriggered: root.armedAction = ""
    }

    // ---- clock ------------------------------------------------------------------------
    SystemClock {
        id: clock
        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }
    readonly property string timeText: {
        const d = clock.date;
        const mm = String(d.getMinutes()).padStart(2, "0");
        const ss = root.showSeconds ? ":" + String(d.getSeconds()).padStart(2, "0") : "";
        if (SettingsData.use24HourClock)
            return String(d.getHours()).padStart(2, "0") + ":" + mm + ss;
        const h = d.getHours() % 12 || 12;
        return (SettingsData.padHours12Hour ? String(h).padStart(2, "0") : String(h)) + ":" + mm + ss;
    }
    readonly property string ampmText: SettingsData.use24HourClock || !SettingsData.showAmPm ? "" : (clock.date.getHours() < 12 ? "AM" : "PM")
    readonly property string dateText: {
        if (SettingsData.lockDateFormat && SettingsData.lockDateFormat.length > 0)
            return clock.date.toLocaleDateString(I18n.locale(), SettingsData.lockDateFormat);
        const isShort = (dateInst?.config?.format ?? "long") === "short";
        return clock.date.toLocaleDateString(I18n.locale(), isShort ? "ddd d MMM" : "dddd d MMMM");
    }

    // ---- wallpaper ----------------------------------------------------------------------
    function fileUrl(path) {
        if (!path)
            return "";
        return "file://" + path.split('/').map(s => encodeURIComponent(s)).join('/');
    }
    readonly property bool customWallpaper: SettingsData.lockScreenWallpaperPath !== ""
    readonly property string monitorWallpaper: SessionData.getMonitorWallpaperImage(screenName) || ""
    readonly property string wallpaperUrl: customWallpaper ? fileUrl(SettingsData.lockScreenWallpaperPath) : (monitorWallpaper !== "" && !monitorWallpaper.startsWith("#") ? fileUrl(monitorWallpaper) : "")
    readonly property string fillName: {
        if (SettingsData.lockScreenWallpaperFillMode !== "")
            return SettingsData.lockScreenWallpaperFillMode;
        const m = customWallpaper ? "Fill" : SessionData.getMonitorWallpaperFillMode(screenName);
        return m === "Scrolling" ? "Fill" : m;
    }

    // ---- notifications --------------------------------------------------------------------
    function plain(s) {
        return (s || "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim();
    }
    readonly property var notifGroups: {
        const out = {};
        for (const g of NotificationService.groupedNotifications || []) {
            const key = (g.appName || "Unknown").toLowerCase();
            if (!out[key])
                out[key] = { app: g.appName || "Unknown", count: 0, latest: null };
            out[key].count += g.count || 0;
            const n = g.latestNotification;
            if (n && (!out[key].latest || n.time > out[key].latest.time))
                out[key].latest = n;
        }
        return Object.values(out).sort((a, b) => b.count - a.count).map(g => ({
                    app: g.app,
                    count: g.count,
                    summary: root.plain(g.latest?.summary),
                    body: root.plain(g.latest?.body)
                }));
    }
    readonly property int notifCount: notifGroups.reduce((n, g) => n + g.count, 0)

    Component.onCompleted: {
        WeatherService.addRef();
        BatteryService.addRef();
        KeyboardLayoutService.consumers++;
        lockerReadyArmed = true;
        forceActiveFocus();
        focusInput();
    }
    Component.onDestruction: {
        WeatherService.removeRef();
        BatteryService.removeRef();
        KeyboardLayoutService.consumers--;
    }

    // ---- logind: tell it once the lock is on screen (lock before sleep waits on this) ----
    // From LockScreenContent.qml; the one change: no session lock (the preview), no message.
    function resetLockState() {
        lockerReadySent = false;
        lockerReadyArmed = true;
        unlocking = false;
        pamState = "";
        if (pam)
            pam.lockMessage = "";
    }

    function sendLockerReadyOnce() {
        if (root.preview)
            return;
        if (lockerReadySent)
            return;
        if (root.unlocking)
            return;
        lockerReadySent = true;
        SessionService.lockerReady();
    }

    function maybeSend() {
        if (!lockerReadyArmed)
            return;
        if (root.unlocking)
            return;
        if (!root.visible || root.opacity <= 0)
            return;
        if (!root.lock || !root.lock.secure)
            return;
        Qt.callLater(() => {
            if (root.visible && root.opacity > 0 && !root.unlocking)
                sendLockerReadyOnce();
        });
    }

    Connections {
        target: root.lock
        enabled: target !== null
        function onSecureChanged() {
            root.maybeSend();
        }
    }

    Connections {
        target: root.Window.window
        enabled: target !== null

        function onAfterAnimating() {
            root.maybeSend();
        }
        function onAfterRendering() {
            root.maybeSend();
        }
    }

    onVisibleChanged: maybeSend()
    onOpacityChanged: maybeSend()

    // ---- Pam's results (as LockScreenContent.qml handled them) ------------------------------
    Connections {
        target: root.pam
        enabled: target !== null

        function onUnlockRequested() {
            root.unlocking = true;
            root.lockerReadyArmed = false;
            root.passwordEdited("");
        }

        function onStateChanged() {
            root.pamState = root.pam.state;
            if (root.pam.state === "")
                return;
            root.unlocking = false;
            if (viewLoader.item)
                viewLoader.item.shake();
            placeholderDelay.restart();
            root.passwordEdited("");
        }

        function onUnlockInProgressChanged() {
            if (!root.pam.unlockInProgress && root.unlocking)
                root.unlocking = false;
        }

        function onU2fPendingChanged() {
            if (root.pam.u2fPending)
                root.clear();
        }

        // between two PAM prompts, the first answer must not be sent again
        function onAwaitingUserInputChanged() {
            if (root.pam.awaitingUserInput)
                root.clear();
        }
    }

    Timer {
        id: placeholderDelay
        interval: 4000
        onTriggered: root.pamState = ""
    }

    onIsLockedChanged: {
        if (isLocked) {
            forceActiveFocus();
            focusInput();
            resetLockState();
            if (SettingsData.lockScreenVideoEnabled)
                videoScreensaver.start();
            return;
        }
        unlocking = false;
    }

    // Moving the mouse or touching the screen restarts a fingerprint reader that gave up.
    HoverHandler {
        enabled: root.pam?.awaitingActivityRetry ?? false
        onPointChanged: root.pam.retryFprintOnActivity()
    }

    PointHandler {
        onActiveChanged: {
            if (active && root.pam)
                root.pam.retryFprintOnActivity();
        }
    }

    // ---- the keys: always here, on every screen, whatever the view does ----------------------
    FocusScope {
        id: input
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => root.handleKey(event)

        // Input methods commit text through a hidden field (as the old lock screen did).
        Loader {
            focus: true
            active: KeyUtils.compositorTextInputSelected(Quickshell.env("QT_IM_MODULES"), Quickshell.env("QT_IM_MODULE"))
            sourceComponent: TextInput {
                focus: true
                width: 1
                height: 1
                opacity: 0
                cursorDelegate: Item {}
                echoMode: TextInput.NoEcho
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                Keys.onPressed: event => {
                    root.handleKey(event);
                    if (!event.accepted && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                        event.accepted = true;
                }
                onTextChanged: {
                    if (text.length === 0)
                        return;
                    const committed = text;
                    text = "";
                    if (root.unlocking || !root.pam || root.pam.authBusy)
                        return;
                    root.insertText(committed);
                }
            }
        }
    }

    // ---- the look ------------------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: "black"
        visible: root.showUi
    }

    Loader {
        id: viewLoader
        anchors.fill: parent
        active: root.showUi
        visible: !videoScreensaver.active
        source: Qt.resolvedUrl("ArchelonLockView.qml")
        onLoaded: {
            const v = item;
            v.accent = Qt.binding(() => Theme.primary);
            v.danger = Qt.binding(() => Theme.error);
            v.font = Qt.binding(() => Theme.fontFamily);
            v.mono = Qt.binding(() => Theme.monoFontFamily);
            v.clockFont = Qt.binding(() => SettingsData.lockScreenFontFamily !== "" ? SettingsData.lockScreenFontFamily : Theme.monoFontFamily);
            v.iconFont = Qt.binding(() => DC.Fonts.icons);
            v.radius = Qt.binding(() => Math.max(2, Math.min(Theme.cornerRadius, 10)));
            v.reduceMotion = Qt.binding(() => SettingsData.reduceMotion);
            v.wallpaper = Qt.binding(() => root.wallpaperUrl);
            v.wallpaperFill = Qt.binding(() => Theme.getFillMode(root.fillName));
            v.backdrop = Qt.binding(() => root.monitorWallpaper.startsWith("#") && !root.customWallpaper ? root.monitorWallpaper : SettingsData.effectiveWallpaperBackgroundColor);

            v.showClock = Qt.binding(() => root.shown(root.clockInst));
            v.timeText = Qt.binding(() => root.timeText);
            v.ampmText = Qt.binding(() => root.ampmText);
            v.showDate = Qt.binding(() => root.shown(root.clockInst) || root.shown(root.dateInst));
            v.dateText = Qt.binding(() => root.dateText);

            v.userName = Qt.binding(() => UserInfoService.fullName || UserInfoService.username);
            v.avatar = Qt.binding(() => PortalService.profileImage === "" ? "" : (PortalService.profileImage.startsWith("/") ? root.fileUrl(PortalService.profileImage) : PortalService.profileImage));
            v.showAvatar = Qt.binding(() => root.profileVisibility === "always" || (root.profileVisibility === "typing" && root.authVisible));
            v.ringColor = Qt.binding(() => SettingsData.avatarRing === "none" ? Theme.primary : Theme.avatarRingColor);
            v.ringWidth = Qt.binding(() => SettingsData.avatarRing === "none" ? 0 : 1);

            v.showField = Qt.binding(() => root.passwordVisibility === "always" || root.authVisible);
            v.typedLength = Qt.binding(() => root.sharedPasswordBuffer.length);
            v.placeholder = Qt.binding(() => root.placeholder());
            v.busy = Qt.binding(() => (root.pam?.authBusy ?? false) && !root.unlocking);
            v.unlocking = Qt.binding(() => root.unlocking);
            v.failed = Qt.binding(() => root.pamState !== "");
            v.message = Qt.binding(() => root.feedback() || (root.fingerprintListening && root.pamState === "" ? "Or touch the fingerprint reader" : ""));
            v.messageIsHint = Qt.binding(() => root.feedbackIsHint() || (root.feedback() === "" && root.fingerprintListening));
            v.capsLock = Qt.binding(() => LockKeyState.capsLock);
            v.fingerprint = Qt.binding(() => root.fingerprintListening);
            v.securityKey = Qt.binding(() => root.canStartSecurityKeyUnlock());
            v.fieldFocused = Qt.binding(() => input.activeFocus || root.activeFocus);

            v.layoutText = Qt.binding(() => root.shown(root.statusInst) && KeyboardLayoutService.layoutCount > 1 && KeyboardLayoutService.layoutKnown ? LayoutCodes.layoutCode(KeyboardLayoutService.currentLayout) : "");
            v.weatherText = Qt.binding(() => root.shown(root.statusInst) && (root.statusInst.config?.showWeather ?? true) && SettingsData.weatherEnabled && WeatherService.weather.available ? (SettingsData.useFahrenheit ? WeatherService.weather.tempF : WeatherService.weather.temp) + "°" : "");
            v.weatherIcon = Qt.binding(() => WeatherService.getWeatherIcon(WeatherService.weather.wCode));
            v.statusBackground = Qt.binding(() => root.shown(root.statusInst) && !!root.statusInst.config?.background);
            v.batteryLevel = Qt.binding(() => root.shown(root.statusInst) && BatteryService.batteryAvailable ? Math.round(BatteryService.displayBatteryLevel) : -1);
            v.batteryCharging = Qt.binding(() => BatteryService.isCharging || BatteryService.isPluggedIn);
            v.batteryLow = Qt.binding(() => BatteryService.isLowBattery);
            v.notifCount = Qt.binding(() => root.shown(root.notifInst) ? root.notifCount : -1);
            v.notifMode = Qt.binding(() => root.notifInst?.config?.mode ?? 1);
            v.notifGroups = Qt.binding(() => root.shown(root.notifInst) ? root.notifGroups : []);

            v.mediaTitle = Qt.binding(() => root.shown(root.statusInst) && (root.statusInst.config?.showMediaPlayer ?? true) ? (MprisController.activePlayer?.trackTitle ?? "") : "");
            v.mediaArtist = Qt.binding(() => MprisController.activePlayer?.trackArtist ?? "");
            v.mediaPlaying = Qt.binding(() => MprisController.activePlayer?.playbackState === MprisPlaybackState.Playing);
            v.mediaCanPrev = Qt.binding(() => MprisController.activePlayer?.canGoPrevious ?? false);
            v.mediaCanNext = Qt.binding(() => MprisController.activePlayer?.canGoNext ?? false);

            v.powerActions = Qt.binding(() => root.powerActions);
            v.armedAction = Qt.binding(() => root.armedAction);
            v.extras = extrasComponent;
            v.avatarDelegate = avatarComponent;

            v.surfaceClicked.connect(() => {
                if (root.preview) {
                    root.closeRequested();
                    return;
                }
                root.armedAction = "";
                root.inputRevealRequested(true);
                root.focusInput();
            });
            v.layoutClicked.connect(() => {
                KeyboardLayoutService.cycle();
                root.focusInput();
            });
            v.mediaPrevious.connect(() => MprisController.previousOrRewind());
            v.mediaToggle.connect(() => MprisController.playPause());
            v.mediaNext.connect(() => MprisController.next());
            v.powerClicked.connect(id => root.powerClicked(id));
            v.securityKeyClicked.connect(() => {
                root.triggerSecurityKeyUnlock();
                root.focusInput();
            });
            root.focusInput();
        }
        onStatusChanged: {
            if (status === Loader.Error)
                root.log.error("Lock screen view failed to load; showing the plain prompt");
        }
    }

    // If the view can't load: still locked, still typing into Pam, a plain prompt.
    Column {
        anchors.centerIn: parent
        spacing: 12
        visible: root.showUi && viewLoader.status === Loader.Error && !videoScreensaver.active

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Locked. Type your password and press Enter."
            color: "#d0d0d0"
            font.pixelSize: 18
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.sharedPasswordBuffer.length > 0 ? "•".repeat(Math.min(root.sharedPasswordBuffer.length, 40)) : " "
            color: "white"
            font.pixelSize: 22
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.feedback() || root.placeholder()
            color: "#ff9090"
            font.pixelSize: 15
        }
    }

    Component {
        id: avatarComponent

        DCircularImage {
            imageSource: PortalService.profileImage === "" ? "" : (PortalService.profileImage.startsWith("/") ? root.fileUrl(PortalService.profileImage) : PortalService.profileImage)
            fallbackIcon: "material:person"
        }
    }

    // Other widgets added to the lock screen in Settings (weather, calendar, …), in a row.
    Component {
        id: extrasComponent

        Row {
            spacing: 16
            // To look at, not to use: nothing on the lock screen may take the keyboard.
            enabled: false

            Repeater {
                model: root.extraInstances

                Item {
                    id: extra
                    required property var modelData
                    width: Math.min(widgetGeometry.savedWidth, 420)
                    height: Math.min(widgetGeometry.savedHeight, 320)

                    DesktopWidgetGeometry {
                        id: widgetGeometry
                        instanceId: extra.modelData.id
                        instanceData: extra.modelData
                        screen: root.screenObject
                        lockScreen: true
                        defaultWidth: content.status === Loader.Ready ? content.contentDefaultWidth : 280
                        defaultHeight: content.status === Loader.Ready ? content.contentDefaultHeight : 180
                    }

                    DesktopWidgetContent {
                        id: content
                        anchors.fill: parent
                        widgetType: extra.modelData.widgetType
                        geometry: widgetGeometry
                        instanceId: extra.modelData.id
                        instanceData: extra.modelData
                        screen: root.screenObject
                        lockScreen: true
                        persistDefaults: false
                    }
                }
            }
        }
    }

    // ---- the video screensaver (Settings › Lock & Login › Advanced) --------------------------
    VideoScreensaver {
        id: videoScreensaver
        anchors.fill: parent
        visible: active && root.showUi && !root.preview
        screenName: root.screenName
        onDismissed: Qt.callLater(() => root.focusInput())
    }
}
