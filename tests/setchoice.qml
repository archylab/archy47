// Choosing from a SetChoice list (Settings: a screen's resolution and refresh rate, scale,
// icon and cursor themes, night light): the pick must reach `chosen`. It once closed the
// list first, which destroyed the clicked line before it could say what was picked.
// Run: QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 /usr/lib/qt6/bin/qml tests/setchoice.qml
// It prints "RESULT chosen=b open=false".
import QtQuick
import QtQuick.Window
import "../shell/src/Modules/ArchelonSettings/Custom/parts"

Window {
    width: 500; height: 400; visible: true
    property string got: "(nothing)"
    SetChoice {
        id: c
        ui: ({ text: Qt.color("white"), muted: Qt.color("gray"), accent: Qt.color("red"), font: "Inter", iconFont: "Inter", radius: 4, surface: Qt.color("black") })
        label: "Resolution"; segmentsUpTo: 0
        options: [["a", "165 Hz"], ["b", "60 Hz"]]
        value: "a"
        onChosen: v => got = v
    }
    function findMouse(item) {
        for (const ch of item.children) {
            if (ch.hoverEnabled !== undefined && ch.cursorShape !== undefined) return ch;
            const r = findMouse(ch); if (r) return r;
        }
        return null;
    }
    function findList(item) {
        for (const ch of item.children) {
            if (ch.positionViewAtIndex !== undefined) return ch;
            const r = findList(ch); if (r) return r;
        }
        return null;
    }
    Timer { interval: 300; running: true; onTriggered: c.open = true }
    Timer { interval: 900; running: true; onTriggered: {
        const list = findList(c);
        const item = list.itemAtIndex(1);
        const m = findMouse(item);
        m.clicked(null);
        console.warn("RESULT chosen=" + got + " open=" + c.open);
        Qt.quit();
    } }
}
