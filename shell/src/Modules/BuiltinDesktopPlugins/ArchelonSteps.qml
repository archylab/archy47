// Archelon: the stages of something in order (a pipeline's, a backup's), as a strip of
// segments: done in the accent, the one under way breathing, a failed one in the danger
// colour, those still to come as the faint track. ArchelonMeter's look, cut in pieces.
import QtQuick
import qs.Common

Row {
    id: strip

    property var steps: []          // each "ok", "busy", "bad" or "idle"

    height: 6
    spacing: steps.length > 12 ? 2 : 4

    Repeater {
        model: strip.steps

        Rectangle {
            id: segment
            required property string modelData

            width: Math.max(2, (strip.width - strip.spacing * (strip.steps.length - 1)) / Math.max(1, strip.steps.length))
            height: strip.height
            radius: height / 2
            color: modelData === "bad" ? Theme.error : modelData === "idle" ? Theme.withAlpha(Theme.surfaceText, 0.09) : Theme.primary

            SequentialAnimation on opacity {
                running: segment.modelData === "busy"
                loops: Animation.Infinite
                NumberAnimation { to: 0.3; duration: 800; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 800; easing.type: Easing.InOutSine }
            }
        }
    }
}
