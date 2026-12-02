.pragma library
// Pure helpers for Archelon's dialogs (no QML, no services): tested with node in
// tests/dialogs.mjs.

// ---- Hyprland's binds (hyprctl binds -j), as people read them ----------------------------
var KEY_NAMES = {
    "Return": "Enter", "space": "Space", "TAB": "Tab", "Tab": "Tab", "slash": "/", "comma": ",", "period": ".", "equal": "=",
    "minus": "−", "grave": "`", "semicolon": ";", "apostrophe": "'", "bracketleft": "[", "bracketright": "]",
    "backslash": "\\", "Print": "Print Screen", "Escape": "Esc", "BackSpace": "Backspace", "Delete": "Delete",
    "left": "←", "right": "→", "up": "↑", "down": "↓",
    "mouse:272": "Left drag", "mouse:273": "Right drag", "mouse:274": "Middle click",
    "mouse:275": "Back button", "mouse:276": "Forward button", "mouse_down": "Scroll down", "mouse_up": "Scroll up",
    "XF86AudioRaiseVolume": "Volume up", "XF86AudioLowerVolume": "Volume down", "XF86AudioMute": "Mute",
    "XF86AudioMicMute": "Mic mute", "XF86MonBrightnessUp": "Brightness up", "XF86MonBrightnessDown": "Brightness down",
    "XF86AudioNext": "Next track", "XF86AudioPrev": "Previous track", "XF86AudioPlay": "Play", "XF86AudioPause": "Pause"
};

function keysOf(b) {
    var m = b.modmask || 0;
    var mods = [];
    if (m & 64) mods.push("Super");
    if (m & 4) mods.push("Ctrl");
    if (m & 8) mods.push("Alt");
    if (m & 1) mods.push("Shift");
    var k = String(b.key || "");
    var key = KEY_NAMES[k] || (k.indexOf("XF86") === 0 ? k.slice(4) : k.length === 1 ? k.toUpperCase() : k);
    return mods.concat([key]).join(" + ");
}

// The cheat sheet's rows: described binds first (in binds.lua's order), then the rest
// (workspace numbers and such) unless `all` is false; filtered by `query`.
function bindRows(binds, query, all) {
    var q = String(query || "").trim().toLowerCase();
    var described = [], rest = [];
    for (var i = 0; i < (binds || []).length; i++) {
        var b = binds[i];
        if (b.submap)
            continue;
        var keys = keysOf(b);
        var desc = b.description || "";
        var row = { keys: keys, title: desc || (String(b.dispatcher || "") + " " + String(b.arg || "")).trim(), described: !!desc };
        if (q && !(row.title.toLowerCase().indexOf(q) >= 0 || keys.toLowerCase().indexOf(q) >= 0))
            continue;
        (desc ? described : rest).push(row);
    }
    return all ? described.concat(rest) : described;
}

// ---- processes (DgopService.allProcesses) ----------------------------------------------
function memoryText(kb) {
    kb = kb || 0;
    if (kb >= 1024 * 1024)
        return (kb / 1024 / 1024).toFixed(1) + " GB";
    if (kb >= 1024)
        return Math.round(kb / 1024) + " MB";
    return kb + " KB";
}

// Sorted and filtered: by "cpu", "memory", "name" or "pid"; numbers biggest first, names A–Z.
function processRows(list, sort, query, limit) {
    var q = String(query || "").trim().toLowerCase();
    var out = (list || []).filter(function (p) {
        if (!q)
            return true;
        return String(p.command || "").toLowerCase().indexOf(q) >= 0 || String(p.fullCommand || "").toLowerCase().indexOf(q) >= 0
            || String(p.pid) === q || String(p.username || "").toLowerCase() === q;
    });
    out.sort(function (a, b) {
        if (sort === "name")
            return String(a.command || "").localeCompare(String(b.command || "")) || a.pid - b.pid;
        if (sort === "pid")
            return a.pid - b.pid;
        if (sort === "memory")
            return (b.memoryKB || 0) - (a.memoryKB || 0) || a.pid - b.pid;
        return (b.cpu || 0) - (a.cpu || 0) || (b.memoryKB || 0) - (a.memoryKB || 0);
    });
    return limit > 0 ? out.slice(0, limit) : out;
}

// ---- clipboard entries (cliphist, via ClipboardService) ------------------------------------------------
// One line of text for an entry's preview: whitespace folded, cut at `max`.
function oneLine(text, max) {
    var t = String(text || "").replace(/\s+/g, " ").trim();
    return t.length > max ? t.slice(0, max - 1) + "…" : t;
}
