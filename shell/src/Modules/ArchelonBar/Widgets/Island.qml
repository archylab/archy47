// archelonIsland: the time in the middle of the bar, which grows into what's happening:
// the track that's playing, or a new notification for a few seconds (IslandFace.qml).
// A click opens Today, or the media tab while music plays; middle click plays or pauses,
// the wheel skips tracks.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: face.implicitWidth

    // IPC opens Today under the clock (DMSShellIPC getPreferredBar("clockButtonRef")).
    Component.onCompleted: root.bar.clockButtonRef = root
    Component.onDestruction: {
        if (root.bar.clockButtonRef === root)
            root.bar.clockButtonRef = null;
    }

    SystemClock {
        id: clock
        precision: SettingsData.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    readonly property var player: MprisController.activePlayer
    readonly property bool hasMedia: !!player && MprisController.stableTitle !== ""

    // A new notification, for a moment (not while Do Not Disturb is on).
    property string pingApp: ""
    property string pingText: ""
    Connections {
        target: NotificationService
        function onArchelonNotified(appName, summary) {
            if (SessionData.doNotDisturb || (!appName && !summary))
                return;
            root.pingApp = appName;
            root.pingText = summary;
            pingTimer.restart();
        }
    }
    Timer {
        id: pingTimer
        interval: 3800
    }

    IslandFace {
        id: face
        ui: root.ui
        time: clock.date.toLocaleTimeString(I18n.locale(), SettingsData.getEffectiveTimeFormat())
        date: clock.date.toLocaleDateString(I18n.locale(), "ddd d MMM")
        hasMedia: root.hasMedia
        playing: root.player?.isPlaying ?? false
        title: MprisController.stableTitle
        artist: MprisController.stableArtist
        art: root.player?.trackArtUrl ?? ""
        pinging: pingTimer.running
        pingApp: root.pingApp
        pingText: root.pingText
        hovered: mouse.containsMouse
        open: root.openFrom(PopoutService.dankDashPopoutLoader?.item)
        reduceMotion: SettingsData.reduceMotion
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => root.activate(event.button)
        onWheel: event => {
            if (!root.hasMedia)
                return;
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
        pingTimer.stop();
        const tabId = root.hasMedia ? "media" : "overview";
        root.openPopout({
            loader: PopoutService.dankDashPopoutLoader,
            triggerSource: root.bar.barId + "-" + root.section + "-" + tabId,
            screenTrigger: true,
            prepare: popout => popout.requestTab(tabId)
        });
    }
}
