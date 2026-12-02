// Archelon's file picker for everything outside the shell: apps (through the desktop
// portal, system/usr/local/lib/archelon/portal-filechooser), plugins and scripts (through
// archelon-file-picker). They ask over IPC; the answer goes to a file they wait for,
// because a choice takes as long as the person takes.
//
//   archelon-shell ipc call filepicker open '<request>'   -> "OK" or "ERROR: why"
//   archelon-shell ipc call filepicker cancel <id>
//   archelon-shell ipc call filepicker isOpen <id>        -> "yes" or "no"
//
// A request is JSON: id (letters, digits, -), reply (a file under
// $XDG_RUNTIME_DIR/archelon-file-picker/, written once: {"paths": [...]}, empty when
// cancelled), and optionally mode ("open", "save", "folder"), title, multiple,
// filters (["*.png", ...]), name (save: the suggested name) and path
// (the folder, or a file to start at).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Modals.FileBrowser

Scope {
    id: root

    readonly property string replyDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-file-picker/"
    property var windows: ({})

    function start(text) {
        let request;
        try {
            request = JSON.parse(text);
        } catch (e) {
            return "ERROR: the request isn't JSON";
        }
        const id = String(request.id ?? ""), reply = String(request.reply ?? "");
        if (!/^[A-Za-z0-9-]{1,64}$/.test(id))
            return "ERROR: id must be letters, digits and -";
        if (!reply.startsWith(replyDir) || !/^[A-Za-z0-9._-]+$/.test(reply.slice(replyDir.length)))
            return "ERROR: reply must be a file in " + replyDir;
        if (windows[id])
            return "ERROR: " + id + " is already open";
        const mode = ["open", "save", "folder"].includes(request.mode) ? request.mode : "open";
        const filters = Array.isArray(request.filters) ? request.filters.filter(f => typeof f === "string" && f !== "").slice(0, 200) : [];
        const window = picker.createObject(root, {
            "requestId": id,
            "reply": reply,
            "saveMode": mode === "save",
            "folderMode": mode === "folder",
            "multiple": mode === "open" && request.multiple === true,
            "fileExtensions": filters,
            "defaultFileName": typeof request.name === "string" ? request.name.replace(/\//g, "") : "",
            "revealPath": typeof request.path === "string" ? request.path : "",
            "browserTitle": typeof request.title === "string" && request.title.trim() !== "" ? request.title.trim().slice(0, 120) : (mode === "save" ? "Save" : mode === "folder" ? "Choose a folder" : "Open")
        });
        if (!window)
            return "ERROR: the picker didn't open";
        windows[id] = window;
        window.open();
        return "OK";
    }

    function answer(window, paths) {
        if (window.answered)
            return;
        window.answered = true;
        // Whole or not at all: the asker reads the file the moment it appears.
        Quickshell.execDetached(["sh", "-c", 'umask 077; printf %s "$1" > "$2.part" && mv "$2.part" "$2"', "sh", JSON.stringify({
                "paths": paths
            }), window.reply]);
    }

    function finish(window) {
        answer(window, []);
        delete windows[window.requestId];
        window.destroy();
    }

    Component {
        id: picker

        FileBrowserModal {
            id: window

            required property string requestId
            required property string reply
            property bool answered: false

            browserType: "system"
            onAccepted: paths => root.answer(window, paths)
            onDialogClosed: Qt.callLater(() => root.finish(window))
        }
    }

    IpcHandler {
        function open(request: string): string {
            return root.start(request);
        }

        // The asker went away (an app closed its own dialog).
        function cancel(id: string): string {
            const window = root.windows[id];
            if (!window)
                return "ERROR: nothing open with that id";
            window.close();
            return "OK";
        }

        function isOpen(id: string): string {
            return root.windows[id] ? "yes" : "no";
        }

        target: "filepicker"
    }
}
