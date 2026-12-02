// The battery popout (replaces Modules/DBar/Popouts/BatteryPopout). BatteryService,
// PowerProfileWatcher and UPower's charge history (read with busctl) into BatteryView.
//
// DMSShell creates it in `batteryPopoutLoader`; PopoutService.openBattery / toggleBattery
// / closeBattery and the bar's battery widget open it.
import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.Services
import qs.Widgets
import "../ArchelonControlCenter/cc.js" as Cc
import "popouts.js" as P

DPopout {
    id: root

    layerNamespace: "archelon:battery"
    property var triggerScreen: null

    popupWidth: 360
    popupHeight: contentLoader.item ? contentLoader.item.implicitHeight : 320
    triggerWidth: 70
    positioning: ""
    screen: triggerScreen
    shouldBeVisible: false
    contentHandlesKeys: true

    onBackgroundClicked: close()
    onShouldBeVisibleChanged: {
        if (shouldBeVisible) {
            chargeHistory.refresh();
            Qt.callLater(() => contentLoader.item?.forceActiveFocus());
        }
    }

    // BatteryService only polls while someone holds a reference.
    property bool batteryRef: false
    readonly property bool wantBattery: shouldBeVisible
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

    readonly property var battery: {
        const b = BatteryService;
        if (!b.batteryAvailable)
            return { present: false, level: 0, icon: "power", state: "No battery" };
        const left = P.duration(b.estimatedSeconds());
        const full = b.isPluggedIn && !b.isCharging && b.batteryLevel >= 95;
        return {
            level: b.displayBatteryLevel,
            icon: b.getBatteryIcon(),
            charging: b.isCharging,
            low: b.isLowBattery && !b.isCharging,
            state: b.isCharging ? "Charging" : full ? "Fully charged" : b.isPluggedIn ? "Plugged in, not charging" : "On battery",
            time: !left ? "" : b.isCharging ? "Full in " + left : b.isPluggedIn ? "" : left + " left"
        };
    }

    readonly property var stats: {
        const b = BatteryService;
        const list = [];
        if (!b.batteryAvailable)
            return list;
        const health = parseInt(b.batteryHealth);
        if (isFinite(health) && health > 0)
            list.push({ label: "Health", value: health + " %", warn: health < 70 });
        if (chargeHistory.temperature)
            list.push({ label: "Temperature", value: Math.round(chargeHistory.temperature) + " °C" });
        if (b.batteryCapacity > 0)
            list.push({ label: "Capacity", value: b.batteryCapacity.toFixed(1) + " Wh" });
        if (Math.abs(b.signedChangeRate) > 0.05)
            list.push({ label: b.signedChangeRate > 0 ? "Charging at" : "Using", value: Math.abs(b.signedChangeRate).toFixed(1) + " W" });
        if (SettingsData.batteryChargeLimit > 0 && SettingsData.batteryChargeLimit < 100)
            list.push({ label: "Charges to", value: SettingsData.batteryChargeLimit + " %" });
        return list;
    }

    readonly property var profiles: PowerProfileWatcher.available ? (PowerProfileWatcher.availableProfiles || []).map(p => ({
                id: p,
                name: ["Saver", "Balanced", "Performance"][p] || Cc.profileName(p),
                icon: Cc.profileIcon(p)
            })) : []

    readonly property var devices: (BatteryService.peripheralDevices || []).map(d => ({ name: d.name, icon: d.icon, level: d.percentage }))

    // UPower's charge history for the last twelve hours.
    QtObject {
        id: chargeHistory
        property var samples: []
        property real start: 0
        property real end: 0
        property real temperature: 0
        property string path: ""
        property bool busy: false
        readonly property string nativePath: (BatteryService.usePreferred ? BatteryService.preferredDevice : BatteryService.device)?.nativePath ?? ""
        // UPower over D-Bus with busctl: the device whose NativePath matches, its
        // properties, and GetHistory("charge", 12 h, 120 points).
        readonly property string script: `np=$1; p=$2; g=
props() { busctl --json=short call org.freedesktop.UPower "$1" org.freedesktop.DBus.Properties GetAll s org.freedesktop.UPower.Device 2>/dev/null; }
mine() { printf %s "$1" | grep -qF "\\"NativePath\\":{\\"type\\":\\"s\\",\\"data\\":\\"$np\\"}"; }
if [ -n "$p" ]; then g=$(props "$p"); mine "$g" || p=; fi
if [ -z "$p" ]; then
  for d in $(busctl --json=short call org.freedesktop.UPower /org/freedesktop/UPower org.freedesktop.UPower EnumerateDevices 2>/dev/null | grep -o '/org/freedesktop/UPower/devices/[A-Za-z0-9_]*'); do
    g=$(props "$d") && mine "$g" && { p=$d; break; }
  done
fi
[ -n "$p" ] || exit 1
echo "$p"; echo "$g"
busctl --json=short call org.freedesktop.UPower "$p" org.freedesktop.UPower.Device GetHistory suu charge 43200 120 2>/dev/null || echo '{}'`

        function refresh() {
            if (!nativePath || busy)
                return;
            busy = true;
            Proc.runCommand(null, ["sh", "-c", script, "sh", nativePath, path], (output, exitCode) => {
                chargeHistory.busy = false;
                const lines = output.trim().split("\n");
                if (exitCode !== 0 || lines.length < 3) {
                    chargeHistory.path = "";
                    return;
                }
                try {
                    const raw = JSON.parse(lines[1]).data[0];
                    const props = {};
                    for (const k in raw)
                        props[k] = raw[k].data;
                    chargeHistory.path = lines[0];
                    chargeHistory.take(props, JSON.parse(lines[2]).data?.[0]);
                } catch (e) {
                    chargeHistory.path = "";
                }
            }, 0);
        }
        function take(props, rows) {
            temperature = typeof props.Temperature === "number" && isFinite(props.Temperature) ? props.Temperature : 0;
            const now = Math.floor(Date.now() / 1000);
            if (!props.HasHistory) {
                samples = [];
                return;
            }
            end = now;
            start = now - 43200;
            samples = P.historySamples(rows, start, now, [now, props.Percentage, props.State]);
            const first = samples.find(s => s[2] !== 0);
            if (first && first[0] > start + 3600)
                start = first[0];
        }
    }
    Timer {
        interval: 60000
        repeat: true
        running: root.shouldBeVisible
        onTriggered: chargeHistory.refresh()
    }

    content: Component {
        BatteryView {
            ui: root.ui
            battery: root.battery
            stats: root.stats
            profiles: root.profiles
            profile: PowerProfileWatcher.currentProfile
            history: chargeHistory.samples
            rangeStart: chargeHistory.start
            rangeEnd: chargeHistory.end
            devices: root.devices
            onProfilePicked: id => {
                if (!PowerProfileWatcher.applyProfile(id))
                    ToastService.showError("Couldn't change the power mode");
            }
            onSettingsRequested: {
                root.close();
                Qt.callLater(() => PopoutService.openSettingsWithTab("power"));
            }
            onCloseRequested: root.close()
        }
    }
}
