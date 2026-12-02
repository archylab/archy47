.pragma library
// Plain-word labels for the control centre (no services here).

// power-profiles-daemon: 0 power saver, 1 balanced, 2 performance.
function profileName(p) { return ["Power saver", "Balanced", "Performance"][p] || "Unknown"; }
function profileIcon(p) { return ["energy_savings_leaf", "balance", "speed"][p] || "bolt"; }
function profileNote(p) {
    return ["Longer battery, a little slower", "The usual", "Fastest, uses more power"][p] || "";
}

// Seconds -> "3h 12m" / "45m".
function duration(seconds) {
    if (!(seconds > 0))
        return "";
    const h = Math.floor(seconds / 3600);
    const m = Math.floor((seconds % 3600) / 60);
    return h > 0 ? h + "h " + m + "m" : m + "m";
}

function initial(name) {
    const s = String(name || "").trim();
    return s ? s[0].toUpperCase() : "";
}

// Section names other code (IPC `control-center openWith`, the old bar) may ask for, to
// the lists this control centre has.
function sectionFor(name) {
    const s = String(name || "");
    if (/^(wifi|network|ethernet)/i.test(s)) return "wifi";
    if (/^bluetooth/i.test(s)) return "bluetooth";
    if (/^(audioOutput|volume|audio|output|sound)/i.test(s)) return "output";
    if (/^(audioInput|inputVolume|mic|input)/i.test(s)) return "input";
    if (/vpn/i.test(s)) return "vpn";
    if (/display/i.test(s)) return "display";
    if (/^(power|battery)/i.test(s)) return "power";
    return "";
}
