// Preview stand-in for Quickshell's Process: "runs" a command by answering with made-up
// output (Outputs.js), so pages built on tools can be drawn offscreen.
import QtQml
import "Outputs.js" as Outputs
QtObject {
    property var command: []
    property bool running: false
    property QtObject stdout: null
    signal exited(int code)
    onRunningChanged: if (running) {
        const out = Outputs.forCommand(command);
        if (stdout) { stdout.text = out; stdout.streamFinished(); }
        running = false;
        exited(0);
    }
}
