pragma Singleton
pragma ComponentBehavior: Bound

// Clipboard history on cliphist + wl-clipboard (the dms clipboard daemon used to keep it).
// The shell itself runs the recorder, `wl-paste --watch` handing every copy to
// `cliphist store` (text and images, in cliphist's usual ~/.cache/cliphist/db), unless
// history is turned off. Pinned ("saved") items are the shell's own: a copy of each is kept
// in ~/.local/state/archelon/clipboard/pins, so clearing the history keeps them. Settings
// (Privacy & Security › Clipboard) are config.json next to them. Paste (Enter) types
// Ctrl+V (Ctrl+Shift+V in a terminal) with wtype when it is installed; otherwise Enter
// copies and you paste yourself.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services

Singleton {
    id: root
    readonly property var log: Log.scoped("ClipboardService")

    readonly property int longTextThreshold: 200

    property bool toolsAvailable: false
    readonly property bool clipboardAvailable: toolsAvailable
    property bool pasteSupported: false
    readonly property bool pasteAvailable: clipboardAvailable && pasteSupported

    readonly property var terminalAppIds: ["kitty", "foot", "footclient", "alacritty", "st", "org.wezfurlong.wezterm", "com.mitchellh.ghostty", "ghostty", "org.kde.konsole", "konsole", "org.gnome.terminal", "gnome-terminal-server", "org.gnome.console", "kgx", "com.gexperts.tilix", "tilix", "terminator", "xfce4-terminal", "lxterminal", "deepin-terminal", "io.elementary.terminal", "rio", "contour", "wayst", "urxvt", "rxvt"]

    readonly property int pageSize: 100
    property var allPinnedEntries: []
    property var pinnedEntries: []
    property var unpinnedEntries: []
    property int unpinnedTotal: 0
    readonly property bool hasMoreUnpinned: unpinnedEntries.length < unpinnedTotal
    property int pinnedCount: allPinnedEntries.length
    property int historyCount: _history.length
    property string searchText: ""
    property string activeFilter: "all"
    property string activeTab: "recents"
    readonly property bool filterActive: searchText.trim().length > 0 || activeFilter !== "all"
    property int selectedIndex: 0
    property bool keyboardNavigationActive: false
    property int refCount: 0
    property bool _launcherCacheValid: false
    property string _launcherCachedQuery: ""
    property var _launcherCachedEntries: []

    // Every history entry cliphist has, newest first: {id, preview, isImage, mimeType, size}.
    property var _history: []
    property var _pins: []           // {pid, file, preview, isImage, mimeType, size, time}
    property int _listSeq: 0

    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/archelon/clipboard"
    readonly property string runtimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-clipboard"

    // Settings, as the dms daemon had them.
    readonly property var configDefaults: ({
            "disabled": false,
            "maxHistory": 100,
            "autoClearDays": 0,
            "clearAtStartup": false,
            "maxEntrySize": 5242880,
            "maxPinned": 25
        })
    property var config: configDefaults
    property bool configLoaded: false
    property var _marks: []          // [[time ms, newest id then], ...] for "forget after"

    signal historyCopied
    signal historyCleared
    signal launcherSearchReady(string query)

    Component.onCompleted: {
        Proc.runCommand("clipboard-setup", ["sh", "-c", "command -v cliphist >/dev/null && command -v wl-paste >/dev/null && command -v wl-copy >/dev/null || exit 3; mkdir -p \"$1/pins\" \"$2\"; rm -f \"$2\"/thumb-*; command -v wtype >/dev/null && echo paste; exit 0", "sh", stateDir, runtimeDir], (output, code) => {
            root.toolsAvailable = code === 0;
            root.pasteSupported = output.indexOf("paste") >= 0;
            if (!root.toolsAvailable) {
                root.log.warn("Clipboard history needs cliphist and wl-clipboard");
                return;
            }
            configFile.path = root.stateDir + "/config.json";
            pinsFile.path = root.stateDir + "/pins.json";
        }, 0);
    }

    // ---- settings -------------------------------------------------------------------------

    FileView {
        id: configFile
        blockLoading: false
        printErrors: false
        onLoaded: root._applyConfigText(text())
        onLoadFailed: root._applyConfigText("")
    }

    function _applyConfigText(text) {
        let parsed = {};
        try {
            parsed = text ? JSON.parse(text) : {};
        } catch (e) {
            log.warn("Unreadable clipboard settings, using the defaults:", e);
        }
        config = Object.assign({}, configDefaults, parsed || {});
        const first = !configLoaded;
        configLoaded = true;
        if (first)
            _startup();
        else
            _restartWatcher();
    }

    function setConfig(key, value) {
        const next = Object.assign({}, config);
        next[key] = value;
        config = next;
        configFile.setText(JSON.stringify(next, null, 2) + "\n");
        if (key === "maxHistory")
            _trim();
        if (key === "autoClearDays")
            _forgetOld();
        _restartWatcher();
    }

    readonly property int _maxItems: (config.maxHistory === undefined ? 100 : config.maxHistory) <= 0 ? 1000000 : config.maxHistory

    function _startup() {
        const begin = () => {
            _restartWatcher();
            _forgetOld();
            refresh();
        };
        if (!config.clearAtStartup) {
            begin();
            return;
        }
        // Once per login (the runtime dir is emptied at logout), not on every shell restart.
        Proc.runCommand("clipboard-clear-at-login", ["sh", "-c", "[ -e \"$1/cleared\" ] && exit 0; cliphist wipe; : > \"$1/cleared\"", "sh", runtimeDir], () => begin(), 0);
    }

    // ---- the recorder -----------------------------------------------------------------------

    // Every copy: kept if it isn't bigger than "Largest item"; cliphist trims to "Keep".
    readonly property string _storeScript: "f=$(mktemp \"${XDG_RUNTIME_DIR:-/tmp}/archelon-clip.XXXXXX\") || exit 0; cat > \"$f\"; n=$(stat -c %s \"$f\"); "
        + "if [ \"$n\" -gt 0 ] && { [ \"$2\" -le 0 ] || [ \"$n\" -le \"$2\" ]; }; then cliphist -max-items \"$1\" store < \"$f\" && echo stored; fi; rm -f \"$f\""

    property bool _watcherWanted: false

    Process {
        id: watcher
        command: ["wl-paste", "--watch", "sh", "-c", root._storeScript, "archelon-clipboard", String(root._maxItems), String(root.config.maxEntrySize || 0)]
        stdout: SplitParser {
            onRead: line => {
                if (line.trim() === "stored")
                    storedDebounce.restart();
            }
        }
        stderr: SplitParser {
            onRead: line => root.log.debug("wl-paste:", line)
        }
        onExited: code => {
            if (root._watcherWanted)
                watcherRestart.start();
        }
    }

    Timer {
        id: watcherRestart
        interval: 3000
        onTriggered: {
            if (root._watcherWanted && !watcher.running)
                watcher.running = true;
        }
    }

    Timer {
        id: storedDebounce
        interval: 250
        onTriggered: {
            root.invalidateLauncherSearchCache();
            if (root.refCount > 0)
                root.refresh();
        }
    }

    function _restartWatcher() {
        const want = toolsAvailable && configLoaded && !config.disabled;
        _watcherWanted = want;
        watcherRestart.stop();
        if (watcher.running)
            watcher.running = false;
        if (want)
            Qt.callLater(() => {
                if (root._watcherWanted)
                    watcher.running = true;
            });
    }

    // ---- "forget after" -----------------------------------------------------------------------

    // cliphist keeps no dates, but its ids only grow: an id at or below the newest id seen N
    // days ago is at least N days old. A mark (time, newest id) is taken every hour.
    FileView {
        id: marksFile
        path: root.toolsAvailable ? root.stateDir + "/marks.json" : ""
        blockLoading: false
        printErrors: false
        onLoaded: {
            try {
                root._marks = JSON.parse(text()) || [];
            } catch (e) {
                root._marks = [];
            }
            root._marksReady = true;
        }
        onLoadFailed: root._marksReady = true
    }

    property bool _marksReady: false
    on_MarksReadyChanged: if (_marksReady && configLoaded) _forgetOld()

    Timer {
        interval: 3600000
        repeat: true
        running: root.toolsAvailable && root.configLoaded
        onTriggered: root._forgetOld()
    }

    function _forgetOld() {
        if (!_marksReady)
            return;     // runs once the marks are read
        _list(entries => {
            const now = Date.now();
            const newest = entries.length ? entries[0].id : 0;
            let marks = (_marks || []).filter(m => m && now - m[0] < 62 * 86400000);
            if (!marks.length || marks[marks.length - 1][1] !== newest)
                marks.push([now, newest]);
            _marks = marks;
            marksFile.setText(JSON.stringify(marks));

            const days = config.autoClearDays || 0;
            if (days <= 0)
                return;
            const old = marks.filter(m => now - m[0] >= days * 86400000);
            if (!old.length)
                return;
            const cutoff = old[old.length - 1][1];
            const stale = entries.filter(e => e.id <= cutoff).map(e => e.id);
            if (stale.length)
                _deleteIds(stale, () => refresh());
        });
    }

    function _trim() {
        _list(entries => {
            if (entries.length > _maxItems)
                _deleteIds(entries.slice(_maxItems).map(e => e.id), () => refresh());
        });
    }

    // ---- reading the history --------------------------------------------------------------------

    FileView {
        id: pinsFile
        blockLoading: false
        printErrors: false
        onLoaded: {
            try {
                root._pins = JSON.parse(text()) || [];
            } catch (e) {
                root._pins = [];
            }
            root._rebuild(false);
        }
    }

    function _savePins() {
        pinsFile.setText(JSON.stringify(_pins, null, 1) + "\n");
    }

    // "[[ binary data 12 KiB png 640x480 ]]"
    function _parseLine(line) {
        const tab = line.indexOf("\t");
        if (tab <= 0)
            return null;
        const id = parseInt(line.substring(0, tab), 10);
        if (isNaN(id))
            return null;
        const preview = line.substring(tab + 1);
        const bin = /^\[\[ binary data (\d+(?:\.\d+)?) (\w+) (\w+)(?: (\d+)x(\d+))? \]\]$/.exec(preview);
        if (bin) {
            const units = { "B": 1, "KiB": 1024, "MiB": 1048576, "GiB": 1073741824 };
            const fmt = bin[3].toLowerCase();
            const image = ["png", "jpeg", "jpg", "gif", "bmp", "webp", "tiff", "svg", "avif"].includes(fmt);
            return {
                "id": id,
                "preview": bin[4] ? fmt.toUpperCase() + " · " + bin[4] + " × " + bin[5] + " · " + bin[1] + " " + bin[2] : preview,
                "isImage": image,
                "mimeType": image ? "image/" + (fmt === "jpg" ? "jpeg" : fmt) : "application/octet-stream",
                "size": Math.round(parseFloat(bin[1]) * (units[bin[2]] || 1)),
                "raw": preview
            };
        }
        return {
            "id": id,
            "preview": preview,
            "isImage": false,
            "mimeType": "text/plain",
            "size": preview.length,
            "raw": preview
        };
    }

    function _list(callback) {
        if (!toolsAvailable)
            return;
        Proc.runCommand(null, ["cliphist", "-preview-width", "4000", "list"], (output, code) => {
            const entries = [];
            if (code === 0) {
                for (const line of output.split("\n")) {
                    const e = line ? _parseLine(line) : null;
                    if (e)
                        entries.push(e);
                }
            }
            callback(entries);
        }, 0, 15000);
    }

    function _pinFor(entry) {
        return _pins.find(p => p.preview === (entry.raw ?? entry.preview)) || null;
    }

    function _pinEntry(p) {
        return {
            "id": -p.pid,
            "pid": p.pid,
            "preview": p.isImage ? p.label || "" : p.preview,
            "raw": p.preview,
            "isImage": !!p.isImage,
            "mimeType": p.mimeType || "text/plain",
            "size": p.size || (p.preview || "").length,
            "pinned": true,
            "file": p.file
        };
    }

    function _matches(entry, query) {
        if (activeFilter !== "all" && getEntryType(entry) !== activeFilter && !(activeFilter === "text" && getEntryType(entry) === "long_text"))
            return false;
        if (!query)
            return true;
        return (entry.preview || "").toLowerCase().indexOf(query) >= 0;
    }

    function _rebuild(keepSelection, limit) {
        const query = searchText.trim().toLowerCase();
        const pins = _pins.map(_pinEntry);
        allPinnedEntries = pins;
        const history = _history.map(e => Object.assign({}, e, { "pinned": _pinFor(e) !== null }));
        const matching = history.filter(e => _matches(e, query));
        unpinnedTotal = matching.length;
        applyEntries(true, pins.filter(e => _matches(e, query)), keepSelection);
        applyEntries(false, matching.slice(0, Math.max(limit || pageSize, pageSize)), keepSelection);
    }

    function updateFilteredModel() {
        _rebuild(false);
    }

    function refresh() {
        if (!clipboardAvailable)
            return;
        const seq = ++_listSeq;
        const shown = unpinnedEntries.length;
        _list(entries => {
            if (seq !== root._listSeq)
                return;
            root._history = entries;
            root._rebuild(true, shown);
        });
    }

    function queueFetch(fromTop, withAllPinned) {
        if (fromTop)
            _rebuild(false);
        else
            refresh();
    }

    function loadMore() {
        if (!hasMoreUnpinned)
            return;
        _rebuild(true, unpinnedEntries.length + pageSize);
    }

    // a refresh keeps the selection on the same entry when rows shift around it
    function applyEntries(pinned, entries, keepSelection) {
        const savedTab = activeTab === "saved";
        const shown = savedTab ? pinnedEntries : unpinnedEntries;
        const selectedId = keepSelection && savedTab === pinned ? shown[selectedIndex]?.id : undefined;

        if (pinned)
            pinnedEntries = entries;
        else
            unpinnedEntries = entries;

        const index = selectedId === undefined ? -1 : entries.findIndex(e => e.id === selectedId);
        if (index >= 0)
            selectedIndex = index;
        clampSelection();
    }

    function clampSelection() {
        const activeCount = (activeTab === "saved" ? pinnedEntries : unpinnedEntries).length;
        if (activeCount === 0) {
            keyboardNavigationActive = false;
            selectedIndex = 0;
            return;
        }
        if (selectedIndex >= activeCount)
            selectedIndex = activeCount - 1;
    }

    function requestLauncherSearch(query, limit) {
        if (!clipboardAvailable)
            return;
        const trimmed = (query || "").toString().trim();
        if (_launcherCacheValid && _launcherCachedQuery === trimmed)
            return;
        _list(entries => {
            const q = trimmed.toLowerCase();
            root._launcherCacheValid = true;
            root._launcherCachedQuery = trimmed;
            root._launcherCachedEntries = entries.filter(e => !q || (e.preview || "").toLowerCase().indexOf(q) >= 0).slice(0, limit > 0 ? limit : 20);
            root.launcherSearchReady(trimmed);
        });
    }

    function getCachedLauncherSearchEntries(query, limit) {
        if (!clipboardAvailable)
            return [];
        const trimmed = (query || "").toString().trim();
        const maxItems = limit > 0 ? limit : 20;
        if (!_launcherCacheValid || _launcherCachedQuery !== trimmed) {
            requestLauncherSearch(trimmed, maxItems);
            return [];
        }
        return _launcherCachedEntries.slice(0, maxItems);
    }

    function invalidateLauncherSearchCache() {
        _launcherCacheValid = false;
        _launcherCachedQuery = "";
        _launcherCachedEntries = [];
    }

    function reset() {
        searchText = "";
        selectedIndex = 0;
        keyboardNavigationActive = false;
        unpinnedEntries = [];
        unpinnedTotal = 0;
        pinnedEntries = [];
        if (refCount > 0)
            refresh();
    }

    // ---- acting on entries --------------------------------------------------------------------------

    function _copyCommand(entry) {
        if (entry.pinned && entry.file)
            return ["sh", "-c", "wl-copy < \"$1\"", "sh", entry.file];
        return ["sh", "-c", "cliphist decode \"$1\" | wl-copy", "sh", String(entry.id)];
    }

    function copyEntry(entry, closeCallback, textOnly) {
        const asText = textOnly === true && entry.isImage;
        const command = asText ? ["wl-copy", "--", entry.preview || ""] : _copyCommand(entry);
        Proc.runCommand(null, command, (output, code) => {
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to copy entry"));
                return;
            }
            ToastService.showInfo(entry.isImage && !asText ? I18n.tr("Image copied to clipboard") : I18n.tr("Copied to clipboard"));
            root.historyCopied();
            if (closeCallback)
                closeCallback();
        }, 0);
    }

    function isTerminalFocused() {
        const appId = (ToplevelManager.activeToplevel?.appId ?? "").toLowerCase();
        if (!appId)
            return false;
        return terminalAppIds.includes(appId) || appId.endsWith("term") || appId.includes("terminal");
    }

    // Ctrl+V into the window that has focus once the dialog is gone.
    Timer {
        id: pasteTimer
        interval: 200
        onTriggered: root.sendPasteKeystroke()
    }

    function sendPasteKeystroke() {
        const keys = isTerminalFocused() ? ["-M", "ctrl", "-M", "shift", "v", "-m", "shift", "-m", "ctrl"] : ["-M", "ctrl", "v", "-m", "ctrl"];
        Proc.runCommand(null, ["wtype"].concat(keys), (output, code) => {
            if (code !== 0)
                ToastService.showError(I18n.tr("Paste failed: %1", "clipboard error toast, %1 is the error message").arg("wtype exit " + code));
        }, 0);
    }

    function pasteClipboard(closeCallback) {
        if (closeCallback)
            closeCallback();
        if (pasteAvailable)
            pasteTimer.start();
    }

    function pasteEntry(entry, closeCallback) {
        if (!pasteAvailable) {
            copyEntry(entry, closeCallback);
            return;
        }
        Proc.runCommand(null, _copyCommand(entry), (output, code) => {
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to copy entry"));
                return;
            }
            if (closeCallback)
                closeCallback();
            pasteTimer.start();
        }, 0);
    }

    function _deleteIds(ids, done) {
        if (!ids.length) {
            if (done)
                done();
            return;
        }
        Proc.runCommand(null, ["sh", "-c", "printf '%s\\n' \"$@\" | cliphist delete", "sh"].concat(ids.map(String)), (output, code) => {
            if (code !== 0)
                root.log.warn("cliphist delete failed:", code);
            if (done)
                done();
        }, 0, 30000);
    }

    function _removePin(pid) {
        const pin = _pins.find(p => p.pid === pid);
        _pins = _pins.filter(p => p.pid !== pid);
        _savePins();
        if (pin && pin.file)
            Quickshell.execDetached(["rm", "-f", pin.file]);
    }

    function removeLocalEntry(entry) {
        _history = _history.filter(e => e.id !== entry.id);
        _rebuild(true, unpinnedEntries.length);
    }

    function deleteEntry(entry) {
        if (entry.pinned && entry.pid !== undefined) {
            _removePin(entry.pid);
            _rebuild(true, unpinnedEntries.length);
            return;
        }
        _deleteIds([entry.id], () => {
            root.removeLocalEntry(entry);
            root.invalidateLauncherSearchCache();
        });
    }

    function deletePinnedEntry(entry, confirmDialog) {
        if (!confirmDialog)
            return;
        confirmDialog.show(I18n.tr("Delete Saved Item?"), I18n.tr("This will permanently remove this saved clipboard item. This action cannot be undone."), function () {
            root.deleteEntry(entry);
            ToastService.showInfo(I18n.tr("Saved item deleted"));
        }, function () {});
    }

    function pinEntry(entry) {
        if (entry.pinned || _pinFor(entry))
            return;
        const max = config.maxPinned || 25;
        if (_pins.length >= max) {
            ToastService.showError(I18n.tr("Maximum pinned entries reached") + " (" + max + ")");
            return;
        }
        const pid = _pins.reduce((m, p) => Math.max(m, p.pid), 0) + 1;
        const file = stateDir + "/pins/" + pid;
        Proc.runCommand(null, ["sh", "-c", "cliphist decode \"$1\" > \"$2\"", "sh", String(entry.id), file], (output, code) => {
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to pin entry"));
                return;
            }
            root._pins = root._pins.concat([{
                    "pid": pid,
                    "file": file,
                    "preview": entry.raw ?? entry.preview,
                    "label": entry.preview,
                    "isImage": !!entry.isImage,
                    "mimeType": entry.mimeType,
                    "size": entry.size,
                    "time": Date.now()
                }]);
            root._savePins();
            root._rebuild(true, root.unpinnedEntries.length);
            ToastService.showInfo(I18n.tr("Entry pinned"));
        }, 0);
    }

    function unpinEntry(entry) {
        const pin = entry.pid !== undefined ? _pins.find(p => p.pid === entry.pid) : _pinFor(entry);
        if (!pin) {
            ToastService.showError(I18n.tr("Failed to unpin entry"));
            return;
        }
        _removePin(pin.pid);
        _rebuild(true, unpinnedEntries.length);
        ToastService.showInfo(I18n.tr("Entry unpinned"));
    }

    Component {
        id: writerComp
        Process {
            property var done: null
            stdinEnabled: true
            onExited: code => {
                if (done)
                    done(code);
                destroy();
            }
        }
    }

    // Runs command with text on its stdin.
    function _withStdin(command, text, done) {
        const proc = writerComp.createObject(root, {
            "command": command,
            "done": done
        });
        proc.running = true;
        proc.write(text);
        proc.stdinEnabled = false;
    }

    function editEntry(entry, text, callback) {
        if (!entry || typeof entry.id !== "number") {
            if (callback)
                callback({
                    "error": "Invalid entry"
                });
            return;
        }
        const finish = code => {
            if (code !== 0) {
                root.log.warn("Failed to edit entry:", code);
                if (callback)
                    callback({
                        "error": "exit " + code
                    });
                return;
            }
            root.refresh();
            if (callback)
                callback({
                    "result": true
                });
        };
        if (entry.pinned && entry.pid !== undefined) {
            const pin = _pins.find(p => p.pid === entry.pid);
            if (!pin)
                return finish(1);
            _withStdin(["sh", "-c", "cat > \"$1\"", "sh", pin.file], text, code => {
                if (code === 0) {
                    root._pins = root._pins.map(p => p.pid !== pin.pid ? p : Object.assign({}, p, {
                                "preview": text.replace(/\n/g, " ").substring(0, 4000),
                                "label": "",
                                "size": text.length
                            }));
                    root._savePins();
                }
                finish(code);
            });
            return;
        }
        // The edited text goes in as the newest entry and the old one goes.
        _withStdin(["sh", "-c", "cliphist store && printf '%s\\n' \"$1\" | cliphist delete", "sh", String(entry.id)], text, finish);
    }

    function clearAll() {
        const savedCount = pinnedCount;
        Proc.runCommand(null, ["cliphist", "wipe"], (output, code) => {
            if (code !== 0) {
                root.log.warn("Failed to clear history:", code);
                return;
            }
            root._history = [];
            root._rebuild(false);
            root.invalidateLauncherSearchCache();
            root.historyCleared();
            if (savedCount > 0)
                ToastService.showInfo(I18n.tr("History cleared. %1 pinned entries kept.", "clipboard toast, %1 is a count of pinned entries").arg(savedCount));
        }, 0);
    }

    function clearFiltered() {
        const query = searchText.trim().toLowerCase();
        const ids = _history.filter(e => _matches(e, query)).map(e => e.id);
        if (!ids.length)
            return;
        _deleteIds(ids, () => {
            root.refresh();
            root.historyCleared();
        });
    }

    // A picture entry as a file URL for its thumbnail (decoded into the runtime dir).
    function loadImage(entry, callback) {
        if (!canPreviewEntry(entry))
            return;
        if (entry.pinned && entry.file) {
            Qt.callLater(() => callback("file://" + entry.file));
            return;
        }
        const file = runtimeDir + "/thumb-" + entry.id;
        Proc.runCommand(null, ["sh", "-c", "[ -s \"$2\" ] || cliphist decode \"$1\" > \"$2\"", "sh", String(entry.id), file], (output, code) => {
            callback(code === 0 ? "file://" + file : "");
        }, 0);
    }

    function getEntryPreview(entry) {
        return entry.preview || "";
    }

    function isTextMimeType(mimeType) {
        if (!mimeType || mimeType.startsWith("text/plain"))
            return true;
        return mimeType === "UTF8_STRING" || mimeType === "STRING" || mimeType === "TEXT";
    }

    function canEditEntry(entry) {
        return !!entry && !(entry.isImage ?? false) && isTextMimeType(entry.mimeType);
    }

    function isImageMimeType(mimeType) {
        return (mimeType || "").toString().toLowerCase().startsWith("image/");
    }

    function canPreviewEntry(entry) {
        return !!entry && !!(entry.isImage ?? false) && typeof entry.id === "number" && isImageMimeType(entry.mimeType);
    }

    function imageDataUrl(data, mimeType) {
        const rawData = (data || "").toString();
        if (rawData.length === 0)
            return "";
        if (rawData.startsWith("data:"))
            return rawData.startsWith("data:image/") ? rawData : "";
        if (!isImageMimeType(mimeType))
            return "";
        return "data:" + mimeType + ";base64," + rawData;
    }

    function getEntryType(entry) {
        if (entry.isImage)
            return "image";
        if (entry.size > longTextThreshold)
            return "long_text";
        return "text";
    }

    function getPinnedEntryByHash(entryHash) {
        if (!entryHash)
            return null;
        return allPinnedEntries.find(entry => entry.hash === entryHash) || null;
    }

    function hashedPinnedEntry(entryHash) {
        return getPinnedEntryByHash(entryHash) !== null;
    }

    onRefCountChanged: {
        if (refCount > 0)
            refresh();
    }
}
