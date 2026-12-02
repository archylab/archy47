// Archelon's on-screen indicators: volume, media volume, play/pause, microphone, brightness,
// switching speakers, Caps/Num Lock, keyboard layout, input method, keep awake, power mode
// and switching workspace. One small card at SettingsData.osdPosition (or a
// per-kind override), shown on every indicator screen for a moment, click-through. Each
// kind has its own switch in Settings (osd*Enabled). DMSShell makes one of these.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import qs.Common
import qs.Services
import qs.DCommon.Common
import "notif.js" as N

Item {
    id: root

    // Screens for indicators, and the subset where the system ones (volume, brightness,
    // locks...) show: an island bar may show those itself.
    property var screens: []
    property var systemScreens: []
    readonly property var systemKinds: ["volume", "mic", "brightness", "idleInhibitor", "powerProfile", "capsLock", "numLock"]

    // What's showing: {kind, icon, label, level, valueText, muted, on}.
    property var current: ({})
    property bool showing: false

    function show(kind, s, ms) {
        if (SessionData.suppressOSD)
            return;
        current = Object.assign({ kind: kind, icon: "", label: "", level: -1, valueText: "", muted: false, lit: true }, s);
        showing = true;
        hideTimer.interval = ms || 1800;
        hideTimer.restart();
    }
    Timer {
        id: hideTimer
        onTriggered: root.showing = false
    }

    // ── What each kind shows ─────────────────────────────────────────────────────────────
    function showVolume() {
        const a = AudioService.sink?.audio;
        if (!a || !SettingsData.osdVolumeEnabled)
            return;
        root.show("volume", {
            icon: AudioService.sinkVolumeIconName || N.volumeIcon(AudioService.sinkVolumePercent, a.muted),
            level: N.fill(AudioService.sinkVolumePercent, 0, 100),
            valueText: a.muted ? "Muted" : AudioService.sinkVolumePercent + "%", muted: a.muted
        });
    }
    function showMic() {
        const a = AudioService.source?.audio;
        if (!a)
            return;
        root.show("mic", {
            icon: a.muted ? "mic_off" : "mic", level: N.fill(AudioService.sourceVolumePercent, 0, 100),
            valueText: a.muted ? "Muted" : AudioService.sourceVolumePercent + "%", muted: a.muted
        });
    }
    function showBrightness() {
        const dev = BrightnessService.getCurrentDeviceInfo();
        const lvl = BrightnessService.brightnessLevel;
        const min = BrightnessService.brightnessMinimum(dev), max = BrightnessService.brightnessMaximum(dev);
        const unit = BrightnessService.brightnessUnit(dev);
        root.show("brightness", {
            icon: BrightnessService.brightnessIconName(dev, lvl) || "light_mode",
            level: N.fill(lvl, min, max), valueText: unit === "%" ? N.percent(lvl, min, max) + "%" : lvl + (unit || "")
        });
    }

    Connections {
        target: AudioService.sink?.audio ?? null
        function onVolumeChanged() { root.showVolume(); }
        function onMutedChanged() { root.showVolume(); }
    }
    readonly property var sink: AudioService.sink
    onSinkChanged: if (showing && current.kind === "volume") showVolume()

    Connections {
        target: AudioService.source?.audio ?? null
        function onMutedChanged() { if (SettingsData.osdMicMuteEnabled) root.showMic(); }
    }
    Connections {
        target: AudioService
        // Plain mic gain changes stay quiet unless asked for: apps rewrite it constantly.
        function onMicVolumeChanged() { if (SettingsData.osdMicVolumeEnabled) root.showMic(); }
        function onAudioOutputCycled(name, icon) {
            if (SettingsData.osdAudioOutputEnabled)
                root.show("audioOutput", { icon: icon || "speaker", label: name }, 2500);
        }
    }

    Connections {
        target: BrightnessService
        function onBrightnessChanged(showOsd) {
            if (showOsd && SettingsData.osdBrightnessEnabled)
                root.showBrightness();
        }
    }

    // Media: the player's own volume, and play/pause with the track.
    readonly property var player: MprisController.activePlayer
    property bool newPlayer: false     // a player that just appeared reports its volume: ignore
    onPlayerChanged: { newPlayer = true; playerSettle.restart(); lastTrack = ""; }
    Timer { id: playerSettle; interval: 2000; onTriggered: root.newPlayer = false }
    property string lastTrack: ""
    Connections {
        target: root.player
        function onVolumeChanged() {
            const p = root.player;
            if (!SettingsData.osdMediaVolumeEnabled || !p?.volumeSupported || root.newPlayer)
                return;
            const pct = Math.round(p.volume * 100);
            root.show("mediaVolume", { icon: pct === 0 ? "music_off" : "music_note", level: N.fill(pct, 0, 100), valueText: pct + "%" });
        }
        function onPlaybackStateChanged() { root.showPlayback(false); }
        function onTrackTitleChanged() { root.showPlayback(true); }
    }
    function showPlayback(trackOnly) {
        const p = root.player;
        if (!SettingsData.osdMediaPlaybackEnabled || !p?.trackTitle || MprisController.isFirefoxYoutubeHoverPreview(p))
            return;
        const meta = MprisController.bestMetadataPlayer(p);
        const title = MprisController.displayTrackTitle(meta) || p.trackTitle;
        const words = meta.trackArtist ? title + " · " + meta.trackArtist : title;
        // A new title while playing is worth a look; the same one only on play/pause.
        if (trackOnly && (words === lastTrack || p.playbackState !== MprisPlaybackState.Playing))
            return;
        lastTrack = words;
        root.show("mediaPlayback", { icon: p.playbackState === MprisPlaybackState.Playing ? "play_arrow" : "pause", label: words }, 2500);
    }

    // Locks, layout, input method.
    readonly property bool capsLock: LockKeyState.capsLock
    property bool capsLast: LockKeyState.capsLock
    onCapsLockChanged: {
        if (LockKeyState.initialized && capsLast !== capsLock && SettingsData.osdCapsLockEnabled)
            show("capsLock", { icon: "keyboard_capslock", label: capsLock ? "Caps Lock on" : "Caps Lock off", lit: capsLock });
        capsLast = capsLock;
    }
    readonly property bool numLock: LockKeyState.numLock
    property bool numLast: LockKeyState.numLock
    onNumLockChanged: {
        if (LockKeyState.initialized && numLast !== numLock && SettingsData.osdNumLockEnabled)
            show("numLock", { icon: "dialpad", label: numLock ? "Num Lock on" : "Num Lock off", lit: numLock });
        numLast = numLock;
    }

    // The layout services poll only while someone watches.
    readonly property bool watchLayout: SettingsData.osdKeyboardLayoutEnabled && KeyboardLayoutService.available
    readonly property bool watchIm: SettingsData.osdInputMethodEnabled && Fcitx5Service.available
    onWatchLayoutChanged: KeyboardLayoutService.consumers += watchLayout ? 1 : -1
    onWatchImChanged: Fcitx5Service.consumers += watchIm ? 1 : -1
    Component.onCompleted: {
        if (watchLayout)
            KeyboardLayoutService.consumers++;
        if (watchIm)
            Fcitx5Service.consumers++;
    }
    Component.onDestruction: {
        if (watchLayout)
            KeyboardLayoutService.consumers--;
        if (watchIm)
            Fcitx5Service.consumers--;
    }
    readonly property string layout: KeyboardLayoutService.layoutKnown ? KeyboardLayoutService.currentLayout : ""
    property string layoutLast: ""
    onLayoutChanged: {
        if (layout && layoutLast && layout !== layoutLast && watchLayout)
            show("keyboardLayout", { icon: "keyboard", label: layout, lit: false });
        layoutLast = layout;
    }
    readonly property string im: Fcitx5Service.currentIMLabel
    property string imLast: ""
    onImChanged: {
        if (im && imLast && im !== imLast && watchIm)
            show("inputMethod", { icon: "keyboard", label: im, lit: false });
        imLast = im;
    }

    // Keep awake, power mode.
    // An Archelon plugin's indicator (archelon.osd(icon, text, level), permission "osd"):
    // the words, or a level bar with the words as its value.
    Connections {
        target: ArchelonPluginHost
        function onOsd(icon, text, level) {
            root.show("plugin", level >= 0 ? { icon: icon, level: level, valueText: text || Math.round(level * 100) + "%" }
                                           : { icon: icon, label: text, lit: true }, 2000);
        }
    }

    Connections {
        target: SessionService
        function onInhibitorChanged() {
            if (SettingsData.osdIdleInhibitorEnabled)
                root.show("idleInhibitor", { icon: "local_cafe", label: SessionService.idleInhibited ? "Keeping awake" : "Sleeps as usual", lit: SessionService.idleInhibited });
        }
    }
    Connections {
        target: PowerProfileWatcher
        function onProfileChanged(profile) {
            if (SettingsData.osdPowerProfileEnabled)
                root.show("powerProfile", { icon: Theme.getPowerProfileIcon(profile), label: N.profileLabel(profile) });
        }
    }

    readonly property var ui: ({
        surface: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, SettingsData.popupTransparency),
        text: Theme.surfaceText, quiet: Theme.surfaceVariantText, accent: Theme.primary, danger: Theme.error,
        line: SettingsData.blurBorderEnabled ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, SettingsData.blurBorderOpacity) : "transparent",
        font: Theme.fontFamily, icons: Fonts.icons, radius: Theme.cornerRadius, ms: SettingsData.animationDuration
    })

    // One card per screen.
    Variants {
        model: root.screens

        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            // Switching workspace is per screen: this screen's own indicator.
            property var wsCurrent: null
            property bool wsShowing: false
            readonly property var ws: SettingsData.osdWorkspaceEnabled && CompositorService.hasWorkspaceIpc ? CompositorService.activeWorkspaceForScreen(modelData?.name ?? "") : null
            property var wsLast: null
            onWsChanged: {
                const id = ws ? ws.id : null;
                if (id !== null && wsLast !== null && id !== wsLast && !CompositorService.overviewActiveForScreen(modelData?.name ?? "") && !SessionData.suppressOSD) {
                    wsCurrent = { kind: "workspace", icon: "space_dashboard", label: N.workspaceLabel(ws), level: -1, lit: false };
                    wsShowing = true;
                    root.showing = false;
                    wsTimer.restart();
                }
                wsLast = id;
            }
            Timer { id: wsTimer; interval: 1500; onTriggered: win.wsShowing = false }
            Connections {
                target: root
                function onCurrentChanged() { win.wsShowing = false; }
            }

            readonly property bool systemHere: root.systemScreens.indexOf(modelData) >= 0
            readonly property var st: wsShowing ? wsCurrent : root.current
            readonly property bool want: wsShowing || (root.showing && (systemHere || root.systemKinds.indexOf(root.current.kind) < 0))
            readonly property int pos: SettingsData.osdPositionFor(st?.kind ?? "")
            readonly property var where: N.spot(pos)

            visible: want || card.opacity > 0
            color: "transparent"
            WlrLayershell.namespace: "archelon:osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            mask: Region {}     // click-through

            anchors.top: where.v === -1
            anchors.bottom: where.v === 1
            anchors.left: where.h === -1
            anchors.right: where.h === 1
            margins.top: 12
            margins.bottom: 24
            margins.left: 12
            margins.right: 12
            implicitWidth: card.implicitWidth
            implicitHeight: card.implicitHeight

            OsdView {
                id: card
                anchors.fill: parent
                ui: root.ui
                vertical: N.vertical(win.pos)
                icon: win.st?.icon ?? ""
                label: win.st?.label ?? ""
                level: win.st?.level ?? -1
                valueText: win.st?.valueText ?? ""
                showValue: SettingsData.osdAlwaysShowValue
                muted: win.st?.muted ?? false
                lit: win.st?.lit ?? true
                opacity: win.want ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: SettingsData.animationDuration } }
            }
        }
    }
}
