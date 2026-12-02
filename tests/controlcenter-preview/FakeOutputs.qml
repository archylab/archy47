import QtQuick
import "../../shell/src/Modules/ArchelonSettings/Custom"

Column {
    id: list
    property var ui: null
    width: parent ? parent.width : 400
    Line { ui: list.ui; first: true; icon: "speaker"; title: "Built-in Audio Analog Stereo"; detail: "In use"; active: true }
    Line { ui: list.ui; icon: "headphones"; title: "WH-1000XM4" }
    Line { ui: list.ui; icon: "tv"; title: "HDMI / DisplayPort 1 (DELL U2723QE)" }
}
