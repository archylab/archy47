pragma Singleton
pragma ComponentBehavior: Bound

// Screen recordings and screenshots, as the bar shows them (no notifications): while
// archelon-record is recording, a stop button with the time sits by the clock; after a
// screenshot or a saved recording it says so there for a few seconds, and a click opens
// the file. archelon-record and archelon-screenshot tell it through IPC
// (`archelon-shell ipc call capture ...`) and fall back to a notification when the shell
// isn't there to listen.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool recording: false
    property real startedAt: 0          // ms since the epoch
    property int seconds: 0             // how long it has been recording
    property string file: ""            // the recording in progress
    // What just happened: "" (nothing), "shot" or "saved"; shown for a few seconds.
    property string flash: ""
    property string flashFile: ""

    // The capture toolbar (Alt + Shift + 5, CaptureOverlay): open or not, and what it last
    // did, so it opens the same way next time (as on a Mac). Recording a selection to begin with.
    property bool toolbarOpen: false
    property string toolbarMode: "record-selection"   // {shot,record}-{screen,window,selection}
    property var lastSelection: null                   // { screen, x, y, w, h } in the screen's coordinates

    // Alt + Shift + 5: the toolbar, or, while recording, stop.
    function toolbar() {
        if (root.recording) {
            Quickshell.execDetached(["archelon-record", "stop"]);
            return;
        }
        root.toolbarOpen = !root.toolbarOpen;
    }

    // Take the shot or start the recording of a rectangle in layout coordinates, once the
    // toolbar has gone from the screen.
    function capture(kind, x, y, w, h) {
        root.toolbarOpen = false;
        const geom = Math.round(x) + "," + Math.round(y) + " " + Math.round(w) + "x" + Math.round(h);
        const tool = kind === "record" ? "archelon-record" : "archelon-screenshot";
        Quickshell.execDetached(["env", "ARCHELON_SHOT_DELAY=0.25", tool, "region", geom]);
    }

    function tick() {
        root.seconds = root.recording ? Math.max(0, Math.floor((Date.now() - root.startedAt) / 1000)) : 0;
    }

    function begin(file, startedSeconds) {
        const start = Number(startedSeconds);
        root.file = file;
        root.startedAt = start > 0 ? start * 1000 : Date.now();
        root.flash = "";
        root.recording = true;
        root.tick();
    }

    function show(kind, file) {
        root.recording = false;
        root.file = "";
        root.flash = kind;
        root.flashFile = file;
        flashTimer.restart();
    }

    // The bar's button: stop while recording, open what was just saved otherwise.
    function activate() {
        if (root.recording) {
            Quickshell.execDetached(["archelon-record", "stop"]);
            return;
        }
        if (root.flashFile)
            Quickshell.execDetached(["xdg-open", root.flashFile]);
        root.flash = "";
        flashTimer.stop();
    }

    // "0:42", "12:05", "1:02:03"
    function clock(total) {
        const h = Math.floor(total / 3600);
        const m = Math.floor(total % 3600 / 60);
        const s = String(total % 60).padStart(2, "0");
        return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + s : m + ":" + s;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.recording
        onTriggered: root.tick()
    }

    Timer {
        id: flashTimer
        interval: root.flash === "saved" ? 6000 : 4000
        onTriggered: root.flash = ""
    }

    // A recording already going when the shell starts (a restart mid-recording).
    Process {
        running: true
        command: ["archelon-record", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /^recording (\d+) (.+)$/.exec(text.trim());
                if (m)
                    root.begin(m[2], m[1]);
            }
        }
    }

    IpcHandler {
        target: "capture"

        // archelon-record started: the file it records to, and when (seconds since the epoch).
        function recording(file: string, started: string): string {
            root.begin(file, started);
            return "ok";
        }

        // archelon-record stopped and saved the file (copied to the clipboard).
        function saved(file: string): string {
            root.show("saved", file);
            return "ok";
        }

        // It stopped without a file (nothing recorded, or it failed).
        function stopped(): string {
            root.recording = false;
            root.file = "";
            return "ok";
        }

        // archelon-screenshot saved a picture (copied to the clipboard).
        function shot(file: string): string {
            root.show("shot", file);
            return "ok";
        }

        // Alt + Shift + 5: open or close the capture toolbar (stops a recording instead).
        function toolbar(): string {
            root.toolbar();
            return "ok";
        }

        function status(): string {
            return root.recording ? "recording " + root.clock(root.seconds) + " " + root.file : "idle";
        }
    }
}
