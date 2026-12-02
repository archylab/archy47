// music: what's playing, while something is; a click opens the dashboard's media tab,
// middle click plays or pauses, the wheel skips.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    readonly property var player: MprisController.activePlayer
    shown: !!player && title !== ""
    readonly property string title: [MprisController.stableTitle, MprisController.stableArtist].filter(part => part).join(" · ")

    BarCell {
        id: cell
        ui: root.ui
        icon: "music_note"
        text: root.title
        quiet: true
        maxTextWidth: Math.min(220, root.bar.width * 0.12)
        open: root.openFrom(PopoutService.dankDashPopoutLoader?.item)
        onClicked: button => root.activate(button)
        onWheel: event => {
            if (event.angleDelta.y > 0)
                MprisController.previousOrRewind();
            else if (event.angleDelta.y < 0)
                MprisController.next();
        }
    }

    function activate(button) {
        if (button === Qt.MiddleButton) {
            if (root.player?.canTogglePlaying)
                root.player.togglePlaying();
            return;
        }
        root.openPopout({
            loader: PopoutService.dankDashPopoutLoader,
            triggerSource: root.bar.barId + "-" + root.section + "-media",
            screenTrigger: true,
            prepare: popout => popout.requestTab("media")
        });
    }
}
