.pragma library
// Plain helpers for Archelon's popouts (no services here, so the views and the previews
// can use them too).

function pad2(n) { return n < 10 ? "0" + n : String(n); }

// "2026-11-30", the key CalendarService files events under.
function dayKey(d) { return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()); }

function sameDay(a, b) {
    return !!a && !!b && a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
}

// Six weeks of days around a month, the week starting on `weekStart` (0 Sunday … 6).
//   [{ date, day, inMonth, key }] × 42
function monthGrid(year, month, weekStart) {
    const first = new Date(year, month, 1);
    const back = (first.getDay() - weekStart + 7) % 7;
    const cells = [];
    for (let i = 0; i < 42; i++) {
        const d = new Date(year, month, 1 - back + i);
        cells.push({ date: d, day: d.getDate(), inMonth: d.getMonth() === month, key: dayKey(d) });
    }
    return cells;
}

// ISO week number of a date.
function weekNumber(d) {
    const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
    const day = t.getUTCDay() || 7;
    t.setUTCDate(t.getUTCDate() + 4 - day);
    const yearStart = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
    return Math.ceil(((t - yearStart) / 86400000 + 1) / 7);
}

// Seconds -> "3h 12m" / "45m" / "".
function duration(seconds) {
    if (!(seconds > 0))
        return "";
    const h = Math.floor(seconds / 3600);
    const m = Math.floor((seconds % 3600) / 60);
    return h > 0 ? h + "h " + m + "m" : m + "m";
}

// Minutes -> "15 minutes" / "1 hour" / "2 hours".
function minutesLabel(min) {
    if (min < 60)
        return min + " minutes";
    const h = min / 60;
    return h === 1 ? "1 hour" : h + " hours";
}

function minutesUntilMorning(now) {
    const target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 8, 0, 0, 0);
    return Math.max(1, Math.round((target.getTime() - now.getTime()) / 60000));
}

// What the duration popout offers: { label, minutes } (0: until I turn it off;
// -1: until tomorrow morning).
function durationOptions(kind) {
    const mins = kind === "idle" ? [15, 30, 60, 120, 240, 480] : [15, 30, 60, 180, 480];
    const list = mins.map(m => ({ label: "For " + minutesLabel(m), minutes: m }));
    if (kind !== "idle")
        list.push({ label: "Until tomorrow morning", minutes: -1 });
    list.push({ label: "Until I turn it off", minutes: 0 });
    return list;
}

// The power menu's actions in plain words. Others (boot entries, custom buttons) come
// with their own label and icon.
const POWER = {
    lock: { label: "Lock", icon: "lock", key: "L" },
    suspend: { label: "Sleep", icon: "bedtime", key: "S" },
    hibernate: { label: "Hibernate", icon: "downloading", key: "H" },
    reboot: { label: "Restart", icon: "restart_alt", key: "R" },
    softreboot: { label: "Soft restart", icon: "cached", key: "" },
    poweroff: { label: "Shut down", icon: "power_settings_new", key: "P", danger: true },
    logout: { label: "Log out", icon: "logout", key: "X" },
    switchuser: { label: "Switch user", icon: "switch_account", key: "U" },
    restart: { label: "Restart the shell", icon: "refresh", key: "" }
};
function powerAction(id, fallback) {
    const known = POWER[id];
    if (known)
        return Object.assign({ id: id }, known);
    return { id: id, label: (fallback && fallback.label) || id, icon: (fallback && fallback.icon) || "bolt", key: (fallback && fallback.key) || "" };
}
// Lock and restarting the shell don't need confirming.
function needsConfirm(id) { return id !== "lock" && id !== "restart"; }

// UPower charge history rows [time, percent, state] in a window, sorted, with today's
// reading last (the logic of the old BatteryHistory.js, trimmed).
function historySamples(rows, start, end, current) {
    const ok = r => Array.isArray(r) && r.length >= 3 && r.every(v => typeof v === "number" && isFinite(v)) && r[1] >= 0 && r[1] <= 100;
    const all = (Array.isArray(rows) ? rows : []).filter(r => ok(r) && r[0] <= end).sort((a, b) => a[0] - b[0]);
    const seen = all.filter((r, i) => i === all.length - 1 || r[0] !== all[i + 1][0]);
    const inside = seen.filter(r => r[0] >= start);
    const before = seen.filter(r => r[0] < start).pop();
    if (before && (!inside.length || inside[0][0] !== start))
        inside.unshift([start, before[1], before[2]]);
    if (ok(current)) {
        if (inside.length && inside[inside.length - 1][0] === end)
            inside.pop();
        inside.push(current);
    }
    return inside;
}
// UPower states that mean on the charger: charging, fully charged, pending charge.
function pluggedState(state) { return state === 1 || state === 4 || state === 5; }
