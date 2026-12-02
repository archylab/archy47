// controlCenterButton: the status icons (network, VPN, Bluetooth, volume, microphone,
// battery, keep awake, do not disturb, as its options say) that open the control centre.
// The wheel sets the volume, right click mutes.
import QtQuick
import qs.Common
import qs.Services
import ".."
import "../bar.js" as Bar

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    // IPC opens the control centre here (DMSShellIPC getPreferredBar("controlCenterButtonRef")).
    Component.onCompleted: root.bar.controlCenterButtonRef = root
    Component.onDestruction: {
        if (root.bar.controlCenterButtonRef === root)
            root.bar.controlCenterButtonRef = null;
    }

    readonly property var icons: {
        const out = [];
        if (root.opt("showNetworkIcon") && NetworkService.networkAvailable)
            out.push(Bar.networkIcon({
                toggling: NetworkService.wifiToggling,
                status: NetworkService.networkStatus,
                ethernet: NetworkService.ethernetConnected,
                cellular: NetworkService.cellularConnected,
                wifiIcon: NetworkService.wifiSignalIcon
            }));
        if (root.opt("showVpnIcon") && NetworkService.vpnAvailable && NetworkService.vpnConnected)
            out.push("vpn_lock");
        if (root.opt("showBluetoothIcon") && BluetoothService.available && BluetoothService.enabled)
            out.push(BluetoothService.connected ? "bluetooth_connected" : "bluetooth");
        if (root.opt("showAudioIcon"))
            out.push(AudioService.sinkVolumeIconName);
        if (root.opt("showMicIcon"))
            out.push(!AudioService.source?.audio || AudioService.source.audio.muted ? "mic_off" : "mic");
        if (root.opt("showBatteryIcon") && BatteryService.batteryAvailable)
            out.push(BatteryService.getBatteryIcon());
        if (root.opt("showIdleInhibitorIcon") && SessionService.idleInhibited)
            out.push("local_cafe");
        if (root.opt("showDoNotDisturbIcon") && SessionData.doNotDisturb)
            out.push("do_not_disturb_on");
        return out.length ? out : ["tune"];
    }

    property real wheelCarry: 0

    BarCell {
        id: cell
        ui: root.ui
        icons: root.icons
        text: root.opt("showAudioPercent") ? AudioService.sinkVolumePercent + "%" : ""
        mono: true
        open: root.openFrom(PopoutService.controlCenterLoader?.item)
        onClicked: button => root.activate(button)
        onWheel: event => {
            const [step, carry] = Bar.wheelStep(event.angleDelta.y, root.wheelCarry);
            root.wheelCarry = carry;
            const audio = AudioService.sink?.audio;
            if (!step || !audio)
                return;
            audio.muted = false;
            audio.volume = Math.max(0, Math.min(AudioService.sinkMaxVolume, audio.volume * 100 + step)) / 100;
            AudioService.playVolumeChangeSoundIfEnabled();
        }
    }

    function activate(button) {
        if (button === Qt.RightButton) {
            AudioService.toggleMute();
            return;
        }
        root.bar.openControlCenter(root, root.section, "");
    }
}
