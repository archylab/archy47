pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services

// Caps Lock and Num Lock, read from the keyboard LEDs the compositor drives
// (/sys/class/leds/inputN::capslock|numlock/brightness; no fork per read). Without
// such LEDs it asks Hyprland (`hyprctl devices -j`, the main keyboard) once a second.
Singleton {
    id: root
    readonly property var log: Log.scoped("LockKeyState")

    property bool capsLock: false
    property bool numLock: false
    // False until the first read, so an OSD doesn't announce the starting state.
    property bool initialized: false

    property string capsPath: ""
    property string numPath: ""
    property bool useHyprctl: false

    Process {
        running: true
        command: ["sh", "-c", "for f in /sys/class/leds/*::capslock /sys/class/leds/*::numlock; do [ -r \"$f/brightness\" ] && echo \"$f/brightness\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                root.capsPath = lines.find(l => l.includes("::capslock/")) || "";
                root.numPath = lines.find(l => l.includes("::numlock/")) || "";
                root.useHyprctl = !root.capsPath && !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE");
                if (!root.capsPath && !root.useHyprctl)
                    root.log.info("No keyboard lock LEDs and no Hyprland: Caps Lock state unknown");
            }
        }
    }

    FileView {
        id: capsFile
        path: root.capsPath
        blockLoading: true
    }

    FileView {
        id: numFile
        path: root.numPath
        blockLoading: true
    }

    Timer {
        interval: 250
        repeat: true
        running: root.capsPath !== ""
        onTriggered: {
            capsFile.reload();
            root.capsLock = parseInt(capsFile.text().trim()) > 0;
            if (root.numPath) {
                numFile.reload();
                root.numLock = parseInt(numFile.text().trim()) > 0;
            }
            root.initialized = true;
        }
    }

    Process {
        id: hyprctlDevices
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards || [];
                    const kb = kbs.find(k => k.main) || kbs[0];
                    if (kb) {
                        root.capsLock = kb.capsLock === true;
                        root.numLock = kb.numLock === true;
                        root.initialized = true;
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.useHyprctl
        onTriggered: hyprctlDevices.running = true
    }
}
