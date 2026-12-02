// volume: the output's level; the wheel changes it, right click mutes, a click opens the
// control centre on the audio output.
import QtQuick
import qs.Services
import ".."
import "../bar.js" as Bar

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: !!AudioService.sink

    property real wheelCarry: 0

    BarCell {
        id: cell
        ui: root.ui
        icon: AudioService.sinkVolumeIconName
        text: AudioService.sink?.audio?.muted ? "" : AudioService.sinkVolumePercent + "%"
        reserve: "100%"
        mono: true
        quiet: !!AudioService.sink?.audio?.muted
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
        root.bar.openControlCenter(root, root.section, "audioOutput");
    }
}
