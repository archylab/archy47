// Predarch desktop widget: a focus timer. 25 minutes of focus, then a 5 minute break.
// Click to start or pause; right-click to reset.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 260
    property real widgetHeight: 170
    property real defaultWidth: 260
    property real defaultHeight: 170
    property real minWidth: 200
    property real minHeight: 140
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    readonly property int focusSecs: (cfg.focusMinutes ?? 25) * 60
    readonly property int breakSecs: (cfg.breakMinutes ?? 5) * 60
    property bool breakTime: false
    property int total: focusSecs
    property int remaining: focusSecs
    readonly property string mmss: String(Math.floor(remaining / 60)).padStart(2, "0") + ":" + String(remaining % 60).padStart(2, "0")

    function reset() {
        tick.running = false;
        breakTime = false;
        total = focusSecs;
        remaining = focusSecs;
    }

    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.remaining > 1) {
                root.remaining -= 1;
                return;
            }
            const wasBreak = root.breakTime;
            root.breakTime = !wasBreak;
            root.total = wasBreak ? root.focusSecs : root.breakSecs;
            root.remaining = root.total;
            Quickshell.execDetached(["notify-send", "-a", "Predarch", "-i", "timer", "Focus timer",
                wasBreak ? "Break's over. Back to it." : "Time for a break."]);
        }
    }

    PixelPanel {
        title: root.breakTime ? "Break" : "Focus"
        icon: root.breakTime ? "coffee" : "timer"
        transparency: root.cfg.transparency ?? 0.8

        Column {
            anchors.centerIn: parent
            width: parent.width
            spacing: 8

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.mmss
                font.family: Theme.displayFontFamily
                font.pixelSize: Math.min(root.height * 0.32, 56)
                color: tick.running ? Theme.primary : Theme.surfaceText
            }

            Row {
                id: blocks
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 3
                readonly property int n: 12
                readonly property int done: Math.floor((1 - root.remaining / root.total) * n)
                Repeater {
                    model: blocks.n
                    delegate: Rectangle {
                        required property int index
                        width: 12
                        height: 8
                        radius: 8
                        color: index < blocks.done ? Theme.primary : "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.primary, 0.35)
                    }
                }
            }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tick.running ? "click to pause · right-click to reset" : "click to start"
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton)
                    root.reset();
                else
                    tick.running = !tick.running;
            }
        }
    }
}
