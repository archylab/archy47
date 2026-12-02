// Archelon's control centre: the popout under the bar's status icons. It reads the
// services (network, Bluetooth, sound, brightness, night light, power, media, battery)
// into ControlCenterView and does what the view asks.
//
// DMSShell creates it in the `controlCenterLoader` LazyLoader and hands it to
// PopoutService as `controlCenterPopout`, so PopoutService.toggleControlCenter(x, y,
// width, section, screen) / openControlCenter / closeControlCenter, the bar widget, and
// `archelon-shell ipc call control-center ...` open this one, anchored under the widget by
// DPopout.setTriggerPosition. `expandedSection` / `pendingSection` take a list's name
// ("wifi", "bluetooth", "output", "input", "vpn", "display", "power"; the old ids such as
// "audioOutput" work too).
//
// The layout is fixed (no edit mode): you and Settings / Lock / Power; the tiles Wi-Fi,
// Bluetooth, Do not disturb, Night light, Power mode, Keep awake, then VPN and Display
// profile when you have any, then tiles plugins add (where = "control-center"); volume, microphone and brightness (one per screen that has
// its own); what's playing; the battery.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Common
import qs.Modules.DisplayConfig
import "cc.js" as Cc
import "../../Services/plugins.js" as PluginJs

DPopout {
    id: root

    layerNamespace: "archelon:control-center"
    fullHeightSurface: true
    resizeMotion: true
    resizeDuration: 180
    resizeCurve: Theme.expressiveCurves.standard

    property string expandedSection: ""
    property string pendingSection: ""
    property var triggerScreen: null
    property var powerMenuModalLoader: null
    readonly property string section: Cc.sectionFor(expandedSection)

    signal lockRequested

    popupWidth: 400
    popupHeight: contentLoader.item ? Math.max(120, contentLoader.item.implicitHeight) : 560
    triggerWidth: 80
    positioning: ""
    screen: triggerScreen
    shouldBeVisible: false
    contentHandlesKeys: true

    function collapseAll() {
        expandedSection = "";
    }

    // A prompt that needs the keyboard (a Wi-Fi password, polkit) closes the panel.
    readonly property bool credentialsPromptOpen: NetworkService.credentialsRequested
    readonly property bool wifiPasswordModalOpen: PopoutService.wifiPasswordModal?.shouldBeVisible ?? false
    readonly property bool polkitModalOpen: PopoutService.polkitAuthModal?.visible ?? false
    readonly property bool powerMenuOpen: powerMenuModalLoader?.item?.shouldBeVisible ?? false
    readonly property bool anyModalOpen: credentialsPromptOpen || wifiPasswordModalOpen || polkitModalOpen || powerMenuOpen

    backgroundInteractive: !anyModalOpen
    hoverDismissSuspended: section !== "" || anyModalOpen
    customKeyboardFocus: anyModalOpen ? WlrKeyboardFocus.None : null
    onBackgroundClicked: close()
    onCredentialsPromptOpenChanged: if (credentialsPromptOpen && shouldBeVisible) close()
    onPolkitModalOpenChanged: if (polkitModalOpen && shouldBeVisible) close()

    onShouldBeVisibleChanged: {
        if (shouldBeVisible) {
            expandedSection = pendingSection;
            pendingSection = "";
            Qt.callLater(() => contentLoader.item?.forceActiveFocus());
            return;
        }
        Qt.callLater(() => {
            if (BluetoothService.adapter && BluetoothService.adapter.discovering)
                BluetoothService.adapter.discovering = false;
        });
    }
    onPopoutClosed: collapseAll()

    // ---- Doing things ----

    // Close first, then open the window, so the two surfaces don't fight over focus.
    function closeThen(fn) {
        close();
        Qt.callLater(fn);
    }

    function headerAction(what) {
        switch (what) {
        case "settings":
            closeThen(() => PopoutService.openSettings());
            return;
        case "lock":
            close();
            lockRequested();
            return;
        case "power":
            if (!powerMenuModalLoader)
                return;
            powerMenuModalLoader.active = true;
            powerMenuModalLoader.item?.openFromControlCenter(Qt.rect(alignedX, alignedY, popupWidth, popupHeight), screen);
            return;
        }
    }

    function toggleTile(id) {
        // A plugin's tile ([[widget]] with where = "control-center"): its click action.
        if (PluginJs.isKey(id)) {
            ArchelonPluginHost.click(id, "left");
            return;
        }
        switch (id) {
        case "wifi":
            if (NetworkService.wifiAvailable && !NetworkService.wifiToggling)
                NetworkService.toggleWifiRadio();
            return;
        case "bluetooth":
            BluetoothService.toggleBluetooth();
            return;
        case "dnd":
            SessionData.setDoNotDisturb(!SessionData.doNotDisturb);
            return;
        case "night":
            NightModeService.toggleNightMode();
            return;
        case "power":
            PowerProfileWatcher.cycleProfile();
            return;
        case "idle":
            SessionService.toggleIdleInhibit();
            return;
        case "vpn":
            NetworkService.toggleVpn();
            return;
        case "display":
            if (SettingsData.displayProfileAutoSelect || displayProfiles.length < 2)
                expandedSection = "display";
            else
                DisplayConfigState.activateProfile(displayProfiles[(displayProfiles.findIndex(p => p.id === activeDisplayProfile) + 1) % displayProfiles.length].id);
            return;
        }
    }

    function moveLevel(id, value) {
        if (id === "volume" || id === "mic") {
            const audio = (id === "volume" ? AudioService.sink : AudioService.source)?.audio;
            if (!audio)
                return;
            SessionData.suppressOSDTemporarily();
            audio.volume = value / 100;
            if (value > 0 && audio.muted)
                audio.muted = false;
            if (id === "volume")
                AudioService.playVolumeChangeSoundIfEnabled();
            return;
        }
        if (id.startsWith("brightness:"))
            BrightnessService.setBrightness(value, id.slice("brightness:".length), true);
    }

    function levelIcon(id) {
        if (id === "volume" || id === "mic") {
            const audio = (id === "volume" ? AudioService.sink : AudioService.source)?.audio;
            if (!audio)
                return;
            SessionData.suppressOSDTemporarily();
            audio.muted = !audio.muted;
        }
    }

    function mediaCommand(what) {
        const player = MprisController.activePlayer;
        if (!player)
            return;
        if (what === "toggle" && player.canTogglePlaying)
            player.togglePlaying();
        else if (what === "previous" && player.canGoPrevious)
            player.previous();
        else if (what === "next" && player.canGoNext)
            player.next();
    }

    // ---- What it shows ----

    readonly property var ui: ({
        surface: Theme.surfaceContainer,
        alpha: SettingsData.popupTransparency,
        text: Theme.surfaceText,
        muted: Theme.surfaceVariantText,
        accent: Theme.primary,
        onAccent: Theme.primaryText,
        tileOn: Theme.ccTileActiveBg,
        tileOnText: Theme.ccTileActiveText,
        danger: Theme.error,
        font: Theme.fontFamily,
        mono: Theme.monoFontFamily,
        iconFont: Fonts.icons,
        radius: Theme.cornerRadius
    })

    readonly property var user: ({
        name: UserInfoService.fullName || UserInfoService.username,
        sub: UserInfoService.username && UserInfoService.hostname ? UserInfoService.username + "@" + UserInfoService.hostname : "",
        image: PortalService.profileImageUrl || "",
        initial: Cc.initial(UserInfoService.fullName || UserInfoService.username)
    })

    function clock(ms) {
        return Qt.formatTime(new Date(ms), SettingsData.use24HourClock ? "HH:mm" : "h:mm AP");
    }

    readonly property var displayAll: DisplayConfigState.validatedProfiles || ({})
    readonly property var displayProfiles: Object.keys(displayAll).filter(id => displayAll[id].name).map(id => ({
                id: id,
                name: displayAll[id].name
            }))
    readonly property string activeDisplayProfile: SessionData.getActiveDisplayProfile(CompositorService.compositor)

    readonly property var wifiTile: {
        const n = NetworkService;
        if (!n.wifiAvailable)
            return {
                id: "wifi", icon: n.ethernetConnected ? "settings_ethernet" : "wifi_off", title: "Network",
                sub: n.ethernetConnected ? "Ethernet" : "Not connected", on: n.ethernetConnected, detail: ""
            };
        const sub = n.wifiToggling ? (n.wifiEnabled ? "Turning off…" : "Turning on…")
                  : n.isWifiConnecting ? (n.connectingSSID || "Connecting…")
                  : !n.wifiEnabled ? (n.ethernetConnected ? "Off · Ethernet connected" : "Off")
                  : n.wifiConnected && n.currentWifiSSID ? n.currentWifiSSID
                  : n.ethernetConnected ? "Ethernet" : "Not connected";
        return {
            id: "wifi", title: "Wi-Fi", sub: sub, on: n.wifiEnabled && !n.wifiToggling, detail: "wifi",
            icon: !n.wifiEnabled ? "wifi_off" : n.wifiConnected || n.isWifiConnecting ? n.wifiSignalIcon : "wifi",
            busy: n.wifiToggling || n.isWifiConnecting
        };
    }

    readonly property var bluetoothTile: {
        const adapter = BluetoothService.adapter;
        const on = BluetoothService.enabled;
        const device = on && adapter?.devices ? adapter.devices.values.find(d => d && d.connected) : null;
        const battery = device && device.batteryAvailable ? " · " + Math.round(device.battery * 100) + " %" : "";
        return {
            id: "bluetooth", title: "Bluetooth", on: on, detail: "bluetooth",
            icon: !on ? "bluetooth_disabled" : device ? "bluetooth_connected" : "bluetooth",
            sub: !on ? "Off" : BluetoothService.connecting ? "Connecting…" : device ? (device.name || device.alias || "Connected") + battery : "On",
            busy: BluetoothService.connecting
        };
    }

    readonly property var tiles: {
        const list = [wifiTile];
        if (BluetoothService.available)
            list.push(bluetoothTile);
        list.push({
            id: "dnd", title: "Do not disturb", icon: SessionData.doNotDisturb ? "do_not_disturb_on" : "do_not_disturb_off",
            on: SessionData.doNotDisturb,
            sub: !SessionData.doNotDisturb ? "Off" : SessionData.doNotDisturbUntil > 0 ? "Until " + clock(SessionData.doNotDisturbUntil) : "On"
        });
        list.push({
            id: "night", title: "Night light", icon: "nightlight", on: NightModeService.nightModeEnabled,
            sub: NightModeService.nightModeEnabled ? SessionData.nightModeTemperature + " K" : "Off"
        });
        if (PowerProfileWatcher.available && PowerProfileWatcher.currentProfile >= 0)
            list.push({
                id: "power", title: "Power mode", detail: "power",
                icon: Cc.profileIcon(PowerProfileWatcher.currentProfile),
                sub: Cc.profileName(PowerProfileWatcher.currentProfile),
                on: PowerProfileWatcher.currentProfile !== 1
            });
        list.push({
            id: "idle", title: "Keep awake", icon: "coffee", on: SessionService.idleInhibited,
            sub: !SessionService.idleInhibited ? "Off" : SessionData.idleInhibitedUntil > 0 ? "Until " + clock(SessionData.idleInhibitedUntil) : "On"
        });
        if (NetworkService.vpnAvailable && (NetworkService.profiles || []).length > 0) {
            const busy = NetworkService.vpnIsBusy || NetworkService.activeState === "activating";
            const up = NetworkService.vpnConnected && NetworkService.activeState === "activated";
            const names = NetworkService.activeNames || [];
            list.push({
                id: "vpn", title: "VPN", detail: "vpn", icon: up ? "vpn_lock" : "vpn_key", on: up, busy: busy,
                sub: busy ? "Connecting…" : !up ? "Not connected" : names.length > 1 ? names[0] + " +" + (names.length - 1) : (names[0] || "Connected")
            });
        }
        if (displayProfiles.length > 0) {
            const active = displayAll[activeDisplayProfile];
            list.push({
                id: "display", title: "Display profile", detail: "display", icon: "monitor",
                on: SettingsData.displayProfileAutoSelect || !!active,
                sub: SettingsData.displayProfileAutoSelect ? "Automatic" : active ? active.name : "None"
            });
        }
        // Then the plugins' tiles, in the order of their plugins.
        return list.concat(PluginJs.tiles(ArchelonPluginHost.widgets, ArchelonPluginHost.data));
    }

    // Screens with their own brightness: the built-in panel's backlight and external
    // monitors over DDC; without either, the software (gamma) ones. Not keyboard lights.
    readonly property var brightnessDevices: {
        const all = (BrightnessService.devices || []).filter(d => !String(d.id).includes("kbd"));
        const hardware = all.filter(d => d.class === "backlight" || d.class === "ddc");
        return hardware.length > 0 ? hardware : all;
    }

    readonly property var levels: {
        const list = [];
        const sink = AudioService.sink;
        if (sink?.audio)
            list.push({
                id: "volume", detail: "output", icon: AudioService.volumeIconName(sink),
                label: "Volume · " + AudioService.displayName(sink),
                value: Math.round(sink.audio.volume * 100), max: AudioService.sinkMaxVolume, muted: sink.audio.muted,
                iconAction: sink.audio.muted ? "Unmute" : "Mute"
            });
        const source = AudioService.source;
        if (source?.audio)
            list.push({
                id: "mic", detail: "input", icon: source.audio.muted ? "mic_off" : "mic",
                label: "Microphone · " + AudioService.displayName(source),
                value: Math.round(source.audio.volume * 100), max: 100, muted: source.audio.muted,
                iconAction: source.audio.muted ? "Unmute" : "Mute"
            });
        BrightnessService.brightnessVersion;
        const several = brightnessDevices.length > 1;
        for (const d of brightnessDevices) {
            const v = BrightnessService.getDeviceBrightness(d.id);
            list.push({
                id: "brightness:" + d.id,
                icon: BrightnessService.brightnessIconName(d, v),
                label: several ? "Brightness · " + (d.class === "backlight" ? "Built-in screen" : BrightnessService.deviceTitle(d)) : "Brightness",
                value: v, min: BrightnessService.brightnessMinimum(d), max: BrightnessService.brightnessMaximum(d),
                unit: BrightnessService.brightnessUnit(d) === "%" ? " %" : ""
            });
        }
        return list;
    }

    readonly property var media: {
        const p = MprisController.activePlayer;
        if (!p || !(p.trackTitle || MprisController.stableTitle))
            return null;
        return {
            title: MprisController.stableTitle || p.trackTitle,
            artist: MprisController.stableArtist || p.trackArtist || "",
            art: p.trackArtUrl || "",
            playing: p.playbackState === MprisPlaybackState.Playing,
            canPrev: p.canGoPrevious,
            canNext: p.canGoNext
        };
    }

    // BatteryService only polls while someone holds a reference.
    property bool batteryRef: false
    readonly property bool wantBattery: shouldBeVisible && BatteryService.batteryAvailable
    onWantBatteryChanged: {
        if (wantBattery === batteryRef)
            return;
        batteryRef = wantBattery;
        if (wantBattery)
            BatteryService.addRef();
        else
            BatteryService.removeRef();
    }
    Component.onDestruction: if (batteryRef) BatteryService.removeRef()

    readonly property var battery: {
        const b = BatteryService;
        if (!b.batteryAvailable)
            return null;
        b.batteryLevel;
        const left = Cc.duration(b.estimatedSeconds());
        return {
            icon: b.getBatteryIcon(),
            text: b.displayBatteryLevelText + " %",
            low: b.isLowBattery && !b.isCharging,
            detail: b.isCharging ? (left ? "Charging · full in " + left : "Charging") : b.isPluggedIn ? "Plugged in" : (left ? left + " left" : "On battery")
        };
    }

    // The list for a section: the Settings app's own where it has one.
    function detailFor(s) {
        const custom = Qt.resolvedUrl("../ArchelonSettings/Custom/");
        switch (s) {
        case "wifi":
            return { title: "Wi-Fi", source: custom + "WifiList.qml", settings: "network" };
        case "bluetooth":
            return { title: "Bluetooth", source: custom + "BluetoothDevices.qml", settings: "bluetooth" };
        case "output":
            return { title: "Sound output", source: custom + "AudioDevices.qml", props: { row: { kind: "output" } }, settings: "sound" };
        case "input":
            return { title: "Microphone", source: custom + "AudioDevices.qml", props: { row: { kind: "input" } }, settings: "sound" };
        case "vpn":
            return { title: "VPN", source: Qt.resolvedUrl("VpnDetail.qml"), settings: "network" };
        case "display":
            return { title: "Display profiles", source: Qt.resolvedUrl("DisplayDetail.qml"), settings: "displays" };
        case "power":
            return { title: "Power mode", source: Qt.resolvedUrl("PowerDetail.qml"), settings: "power" };
        }
        return null;
    }

    content: Component {
        ControlCenterView {
            // `archelon-shell ipc call control-center back`
            function goBack() {
                root.expandedSection = "";
            }

            ui: root.ui
            user: root.user
            tiles: root.tiles
            levels: root.levels
            media: root.media
            battery: root.battery
            section: root.section
            detail: root.detailFor(root.section)
            maxHeight: root.maxBodyHeight > 0 ? root.maxBodyHeight : 900

            onTileToggled: id => root.toggleTile(id)
            onOpenSection: id => {
                root.expandedSection = id;
                if (id === "wifi" && NetworkService.wifiEnabled)
                    NetworkService.scanWifi();
            }
            onLevelMoved: (id, value) => root.moveLevel(id, value)
            onLevelIcon: id => root.levelIcon(id)
            onMediaCommand: what => root.mediaCommand(what)
            onHeaderAction: what => root.headerAction(what)
            onSettingsPage: where => root.closeThen(() => PopoutService.openSettingsWithTab(where))
            onCloseRequested: root.close()
        }
    }
}
