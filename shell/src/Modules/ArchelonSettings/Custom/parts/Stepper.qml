// A number with − and +: `value` between min and max in `step`s, shown by `format`.
import QtQuick

Row {
    id: st
    property var ui: null
    property real value: 0
    property real min: 0
    property real max: 100
    property real step: 1
    property var format: v => String(v)
    signal changed(real value)
    spacing: 4
    Pill {
        ui: st.ui; icon: "remove"; enabled: st.value > st.min
        onClicked: st.changed(Math.max(st.min, st.value - st.step))
    }
    Text {
        width: Math.max(64, implicitWidth)
        height: 30
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: st.format(st.value)
        font.family: st.ui.font
        font.pixelSize: 13
        color: st.ui.text
    }
    Pill {
        ui: st.ui; icon: "add"; enabled: st.value < st.max
        onClicked: st.changed(Math.min(st.max, st.value + st.step))
    }
}
