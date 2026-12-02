// The capture toolbar (Alt + Shift + 5): drawing, moving and resizing a selection,
// clicking a window or the screen, and the keys.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_capture.qml
import QtQuick
import QtTest
import "../shell/src/Modules/ArchelonDialogs/views"

Item {
    id: top
    width: 1280; height: 800
    property var got: []
    property int closed: 0

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#3a1a20" }
            GradientStop { position: 1; color: "#120b0c" }
        }
    }
    // Two made-up windows, as CaptureOverlay passes them: the floating one first.
    Rectangle { x: 700; y: 120; width: 500; height: 360; color: "#2a2426"; border.color: "#555" }
    Rectangle { x: 40; y: 60; width: 600; height: 560; color: "#1d1a1b"; border.color: "#555" }

    CaptureView {
        id: view
        anchors.fill: parent
        ui: ({ surface: "#141012", alpha: 1, text: "#f0dede", muted: "#9c8b8d", accent: "#ffb3b6", onAccent: "#561d22",
               danger: "#ffb4ab", font: "Inter", mono: "monospace", iconFont: "Material Symbols Rounded", radius: 4 })
        windows: [{ x: 700, y: 120, w: 500, h: 360 }, { x: -100, y: 60, w: 740, h: 560 }]
        onModePicked: id => modeId = id
        onChosen: (kind, x, y, w, h) => top.got.push([kind, x, y, w, h])
        onCloseRequested: top.closed++
    }

    TestCase {
        name: "Capture"
        when: windowShown

        function init() {
            top.got = [];
            top.closed = 0;
            view.modeId = "record-selection";
            view.reset(null);
            view.forceActiveFocus();
        }
        function last() { return top.got[top.got.length - 1]; }

        function test_starts_recording_the_middle() {
            compare(view.mode.id, "record-selection");
            compare([view.sx, view.sy, view.sw, view.sh], [320, 200, 640, 400]);
            keyClick(Qt.Key_Return);
            compare(last(), ["record", 320, 200, 640, 400]);
        }
        function test_last_selection_comes_back() {
            view.reset({ x: 10, y: 20, w: 300, h: 200 });
            compare([view.sx, view.sy, view.sw, view.sh], [10, 20, 300, 200]);
            view.reset({ x: 1200, y: 20, w: 300, h: 200 });   // doesn't fit any more
            compare([view.sx, view.sy, view.sw, view.sh], [320, 200, 640, 400]);
        }
        function test_opened_before_it_has_a_size() {
            const v = Qt.createQmlObject('import QtQuick; import "../shell/src/Modules/ArchelonDialogs/views"; CaptureView { ui: ({ radius: 2, accent: "red", text: "white", surface: "black" }) }', top);
            v.reset(null);
            compare([v.sw, v.sh], [0, 0]);
            v.width = 1000; v.height = 600;
            compare([v.sx, v.sy, v.sw, v.sh], [250, 150, 500, 300]);
            v.destroy();
        }
        function test_draw_a_new_selection() {
            mouseDrag(view, 100, 100, 200, 150);
            compare([view.sx, view.sy, view.sw, view.sh], [100, 100, 200, 150]);
            // Backwards works too.
            mousePress(view, 1100, 500); mouseMove(view, 1050, 450, -1, Qt.LeftButton); mouseMove(view, 900, 400, -1, Qt.LeftButton); mouseRelease(view, 900, 400);
            compare([view.sx, view.sy, view.sw, view.sh], [900, 400, 200, 100]);
        }
        function test_a_click_outside_keeps_it() {
            mouseClick(view, 100, 100);
            compare([view.sx, view.sy, view.sw, view.sh], [320, 200, 640, 400]);
        }
        function test_move_stays_on_screen() {
            mouseDrag(view, 500, 300, 100, 50);
            compare([view.sx, view.sy], [420, 250]);
            mouseDrag(view, 600, 400, 2000, 2000);
            compare([view.sx, view.sy, view.sw, view.sh], [640, 400, 640, 400]);
        }
        function test_resize_by_corner_and_edge() {
            mouseDrag(view, 960, 600, 40, 30);              // bottom-right corner
            compare([view.sx, view.sy, view.sw, view.sh], [320, 200, 680, 430]);
            mouseDrag(view, 320, 400, -20, 0);              // left edge
            compare([view.sx, view.sw], [300, 700]);
            mouseDrag(view, 300, 400, 2000, 0);             // past the right edge: never inside out
            verify(view.sw >= view.minSize);
        }
        function test_double_click_in_it_takes_it() {
            view.modeId = "shot-selection";
            mouseDoubleClickSequence(view, 600, 400);
            compare(last(), ["shot", 320, 200, 640, 400]);
        }
        function test_window_mode() {
            view.modeId = "shot-window";
            mouseMove(view, 800, 200);
            compare(view.hovered, 0);
            mouseClick(view, 800, 200);
            compare(last(), ["shot", 700, 120, 500, 360]);
            // A window partly off this screen: only what's on it.
            view.modeId = "record-window";
            mouseClick(view, 300, 300);
            compare(last(), ["record", 0, 60, 640, 560]);
            // Nothing there: nothing happens.
            const n = top.got.length;
            mouseClick(view, 900, 650);
            compare(top.got.length, n);
        }
        function test_screen_mode() {
            view.modeId = "shot-screen";
            mouseClick(view, 50, 50);
            compare(last(), ["shot", 0, 0, 1280, 800]);
        }
        function test_keys() {
            keyClick(Qt.Key_Right);
            compare(view.modeId, "shot-screen");        // wraps round
            keyClick(Qt.Key_Left);
            keyClick(Qt.Key_Left);
            compare(view.modeId, "record-window");
            keyClick(Qt.Key_Escape);
            compare(top.closed, 1);
        }
        function test_toolbar_buttons() {
            // The toolbar swallows clicks: nothing is drawn under it.
            const before = [view.sx, view.sy, view.sw, view.sh];
            mouseClick(view, 640, 800 - 72 - 26);
            compare(top.got.length, 0);
            compare([view.sx, view.sy, view.sw, view.sh], before);
        }
    }
}
