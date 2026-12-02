// Archelon desktop widget: a focus timer. 25 minutes of focus, then a 5 minute break.
// Click to start or pause; right-click to reset. A thin ring shows the time gone.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 300
    property real widgetHeight: 160
    property real defaultWidth: 300
    property real defaultHeight: 160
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
            Quickshell.execDetached(["notify-send", "-a", "Archelon", "-i", "timer", "Focus timer",
                wasBreak ? "Break's over. Back to it." : "Time for a break."]);
        }
    }

    ArchelonCard {
        title: root.breakTime ? "Break" : "Focus"
        detail: tick.running ? "Click to pause" : (root.remaining < root.total ? "Paused" : "Click to start")
        transparency: root.cfg.transparency ?? 0.72

        Item {
            anchors.fill: parent

            // Progress ring: a faint full circle, the elapsed part in the accent colour.
            Canvas {
                id: ring
                readonly property real progress: 1 - root.remaining / root.total
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                width: Math.min(parent.height, parent.width * 0.45)
                height: width
                onProgressChanged: requestPaint()
                Connections {
                    target: Theme
                    function onPrimaryChanged() { ring.requestPaint(); }
                }
                onPaint: {
                    const ctx = getContext("2d");
                    const r = width / 2 - 3;
                    ctx.reset();
                    ctx.lineWidth = 3;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = Theme.withAlpha(Theme.surfaceText, 0.09);
                    ctx.beginPath();
                    ctx.arc(width / 2, height / 2, r, 0, Math.PI * 2);
                    ctx.stroke();
                    if (progress > 0) {
                        ctx.strokeStyle = Theme.primary;
                        ctx.beginPath();
                        ctx.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * progress);
                        ctx.stroke();
                    }
                }
                DIcon {
                    anchors.centerIn: parent
                    name: tick.running ? "pause" : (root.breakTime ? "coffee" : "play_arrow")
                    size: parent.width * 0.32
                    color: tick.running ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.7)
                }
            }

            StyledText {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.mmss
                fontToken: "display"
                font.weight: Font.Light
                font.features: { "tnum": 1 }
                font.letterSpacing: -1
                font.pixelSize: Math.min(root.height * 0.3, 52)
                color: Theme.surfaceText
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
