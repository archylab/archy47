.pragma library
// Archelon Settings: the thinking (no QML in here, so Node tests it: tests/settings.mjs).
// schema.js says what the sections hold (SCHEMA.md); this turns a section page into what
// the view draws, given the current values, and searches every setting.

// The row's kind: the one kind key it has.
var KINDS = ["group", "toggle", "slider", "choice", "text", "color", "action", "page", "custom", "info"];

function kindOf(row) {
    for (var i = 0; i < KINDS.length; i++)
        if (row[KINDS[i]] !== undefined)
            return KINDS[i];
    return "";
}

// The key a row reads and writes, if it has one.
function keyOf(row) {
    var k = kindOf(row);
    if (k === "toggle" || k === "slider" || k === "choice" || k === "text" || k === "color")
        return row[k];
    return "";
}

// "name" -> SettingsData, "session:name", "bar:name", "cmd:name".
function parseKey(key) {
    var i = key.indexOf(":");
    if (i < 0)
        return { store: "settings", name: key };
    return { store: key.slice(0, i), name: key.slice(i + 1) };
}

// `when`: "key", "!key", "key=value", "key!=value". get(key) gives the current value.
function shown(row, get) {
    var w = row.when;
    if (!w)
        return true;
    var m = /^(.+?)(!=|=)(.*)$/.exec(w);
    if (m) {
        var v = get(m[1]);
        var same = String(v) === m[3];
        return m[2] === "=" ? same : !same;
    }
    if (w.charAt(0) === "!")
        return !get(w.slice(1));
    return !!get(w);
}

function sectionById(sections, id) {
    for (var i = 0; i < sections.length; i++)
        if (sections[i].id === id)
            return sections[i];
    return null;
}

// The rows of a section ("" page) or one of its pages.
function rowsOf(section, page) {
    if (!section)
        return [];
    if (!page)
        return section.rows || [];
    var p = (section.pages || {})[page];
    return p ? (p.rows || []) : [];
}

function pageTitle(section, page) {
    if (!section || !page)
        return "";
    var p = (section.pages || {})[page];
    return p ? (p.title || page) : page;
}

// What the view draws: cards of rows. A `group` row starts a card with that heading;
// rows before the first group form a card without one. Hidden rows (`when`) are left
// out, and so is a card left empty. Each drawn row carries its value and its place in
// the schema (index), so the view can say which row changed.
function cards(section, page, get) {
    var rows = rowsOf(section, page);
    var out = [];
    var card = null;
    for (var i = 0; i < rows.length; i++) {
        var r = rows[i];
        var kind = kindOf(r);
        if (!kind)
            continue;
        if (kind === "group") {
            card = { title: r.group, hint: r.hint || "", rows: [] };
            out.push(card);
            continue;
        }
        if (!shown(r, get))
            continue;
        if (!card) {
            card = { title: "", hint: "", rows: [] };
            out.push(card);
        }
        var key = keyOf(r);
        card.rows.push({ kind: kind, index: i, row: r, key: key, value: key ? get(key) : undefined });
    }
    return out.filter(function (c) { return c.rows.length > 0; });
}

// A choice's label for a value (for menus, and for search results).
function choiceLabel(row, value) {
    var opts = row.options || [];
    for (var i = 0; i < opts.length; i++)
        if (String(opts[i][0]) === String(value))
            return opts[i][1];
    return value === undefined || value === null ? "" : String(value);
}

// ---- sliders ------------------------------------------------------------------------------
// min, max and step are in the units people see. `scale`: what's stored times scale is what
// they see (0.75 stored, 75 % shown). `offValue`: a stored value meaning "automatic / not
// set" (a switch beside the slider turns it off and on; on writes `fallback`, or min).
function sliderShown(row, stored) {
    var v = Number(stored);
    return row.scale ? v * row.scale : v;
}

function sliderStored(row, shown) {
    var v = row.scale ? shown / row.scale : shown;
    return Number(v.toFixed(6));
}

function sliderOff(row, stored) {
    return row.offValue !== undefined && String(stored) === String(row.offValue);
}

// Where the handle sits, 0..1.
function sliderT(row, stored) {
    var min = row.min === undefined ? 0 : row.min;
    var max = row.max === undefined ? 100 : row.max;
    if (max <= min || sliderOff(row, stored))
        return 0;
    return Math.max(0, Math.min(1, (sliderShown(row, stored) - min) / (max - min)));
}

// A slider's value as people read it.
function formatValue(row, v) {
    if (sliderOff(row, v))
        return row.offLabel || "Auto";
    if (v === undefined || v === null || isNaN(v))
        return "";
    var u = row.unit || "";
    if (!row.scale && u === "%" && row.max !== undefined && row.max <= 1)
        return Math.round(Number(v) * 100) + "%";      // stored as 0..1, read as a percentage
    var shown = sliderShown(row, v);
    var step = row.step || 1;
    var digits = step >= 1 ? 0 : Math.min(3, Math.ceil(-Math.log(step) / Math.LN10 - 1e-9));
    var n = shown.toFixed(digits);
    if (!u)
        return n;
    return u === "%" ? n + "%" : n + " " + u;
}

// The stored value for a handle position 0..1, kept to the step and range.
function sliderValue(row, t) {
    var min = row.min === undefined ? 0 : row.min;
    var max = row.max === undefined ? 100 : row.max;
    var step = row.step || 1;
    t = Math.max(0, Math.min(1, t));
    var v = min + Math.round(((max - min) * t) / step) * step;
    v = Math.max(min, Math.min(max, v));
    return sliderStored(row, Number(v.toFixed(6)));
}

// One step up or down (← →), from a stored value to a stored value.
function sliderStep(row, stored, delta) {
    var min = row.min === undefined ? 0 : row.min;
    var max = row.max === undefined ? 100 : row.max;
    var step = row.step || 1;
    var cur = sliderOff(row, stored) ? (row.fallback !== undefined ? sliderShown(row, row.fallback) : min) : sliderShown(row, stored);
    var v = Math.max(min, Math.min(max, Math.round((cur + delta * step - min) / step) * step + min));
    return sliderStored(row, Number(v.toFixed(6)));
}

// What the switch beside an offValue slider writes when turned on.
function sliderOnValue(row) {
    return row.fallback !== undefined ? row.fallback : sliderStored(row, row.min === undefined ? 0 : row.min);
}

// The next or previous choice (← → on a focused choice row).
function stepChoice(row, value, delta) {
    var opts = row.options || [];
    if (!opts.length)
        return value;
    var i = -1;
    for (var j = 0; j < opts.length; j++)
        if (String(opts[j][0]) === String(value))
            i = j;
    i = Math.max(0, Math.min(opts.length - 1, (i < 0 ? 0 : i + delta)));
    return opts[i][0];
}

// ---- search ------------------------------------------------------------------------------
// Every row with a label, in every section and page, scored against the query: each word
// typed must start a word of the row's label, hint, keywords, group, page or section
// ("dark" finds "Dark mode"; "do dist" finds "Do not disturb").
function words(s) {
    return String(s || "").toLowerCase().replace(/[^a-z0-9#%+]+/g, " ").trim().split(" ").filter(function (w) { return w; });
}

function labelOf(row) {
    var k = kindOf(row);
    if (k === "action")
        return row.action;
    if (k === "page")
        return row.label || "";
    if (k === "custom")
        return row.label || "";
    return row.label || "";
}

function searchIndex(sections) {
    var out = [];
    for (var s = 0; s < sections.length; s++) {
        var sec = sections[s];
        var pages = [""].concat(Object.keys(sec.pages || {}));
        for (var p = 0; p < pages.length; p++) {
            var rows = rowsOf(sec, pages[p]);
            var group = "";
            for (var i = 0; i < rows.length; i++) {
                var r = rows[i];
                var kind = kindOf(r);
                if (kind === "group") {
                    group = r.group;
                    continue;
                }
                var label = labelOf(r);
                if (!label || kind === "info")
                    continue;
                out.push({
                    section: sec.id, sectionTitle: sec.title, icon: sec.icon || "settings",
                    page: pages[p], pageTitle: pageTitle(sec, pages[p]), index: i, kind: kind,
                    label: label, hint: r.hint || "", group: group,
                    strong: words(label),
                    weak: words([r.hint || "", (r.keywords || []).join(" "), group,
                                 (r.options || []).map(function (o) { return o[1]; }).join(" ")].join(" ")),
                    place: words(sec.title + " " + pageTitle(sec, pages[p]))
                });
            }
        }
        // The section itself: typing "sound" finds Sound.
        out.push({ section: sec.id, sectionTitle: sec.title, icon: sec.icon || "settings", page: "", pageTitle: "",
                   index: -1, kind: "section", label: sec.title, hint: sec.blurb || "", group: "",
                   strong: words(sec.title), weak: words((sec.blurb || "") + " " + (sec.keywords || []).join(" ")), place: [] });
    }
    return out;
}

function startsAny(list, w) {
    for (var i = 0; i < list.length; i++)
        if (list[i].indexOf(w) === 0)
            return list[i] === w ? 2 : 1;
    return 0;
}

function search(index, query, limit) {
    var q = words(query);
    if (!q.length)
        return [];
    var hits = [];
    for (var i = 0; i < index.length; i++) {
        var e = index[i];
        var score = 0;
        var ok = true;
        for (var j = 0; j < q.length; j++) {
            var a = startsAny(e.strong, q[j]);
            var b = a ? 0 : startsAny(e.weak, q[j]);
            var c = a || b ? 0 : startsAny(e.place, q[j]);
            if (!a && !b && !c) {
                ok = false;
                break;
            }
            score += a ? 10 + a * 2 : b ? 4 + b : 1;
        }
        if (!ok)
            continue;
        if (e.kind === "section")
            score += 6;                     // the section itself first, for its own name
        if (e.label.toLowerCase().indexOf(q.join(" ")) === 0)
            score += 8;                     // typed the start of the label
        if (e.page)
            score -= 1;                     // the main page before Advanced
        hits.push({ score: score, entry: e });
    }
    hits.sort(function (x, y) { return y.score - x.score || x.entry.label.length - y.entry.label.length; });
    return hits.slice(0, limit || 40).map(function (h) { return h.entry; });
}

// Problems in a schema (tests run it; the shell logs them): unknown kinds, pages that
// don't exist, a key in two rows.
function check(sections) {
    var errs = [];
    var seen = {};
    var ids = {};
    for (var s = 0; s < sections.length; s++) {
        var sec = sections[s];
        if (!sec.id || !sec.title)
            errs.push("section " + s + ": needs id and title");
        if (ids[sec.id])
            errs.push("section " + sec.id + ": id used twice");
        ids[sec.id] = true;
        var pages = [""].concat(Object.keys(sec.pages || {}));
        for (var p = 0; p < pages.length; p++) {
            var rows = rowsOf(sec, pages[p]);
            for (var i = 0; i < rows.length; i++) {
                var r = rows[i];
                var where = sec.id + (pages[p] ? "/" + pages[p] : "") + "[" + i + "]";
                var kinds = KINDS.filter(function (k) { return r[k] !== undefined; });
                if (kinds.length !== 1)
                    errs.push(where + ": needs exactly one kind (" + (kinds.join(", ") || "none") + ")");
                var k = kinds[0];
                if (k === "page" && !(sec.pages || {})[r.page])
                    errs.push(where + ": no page " + r.page);
                if (k === "action" && !r.run && !r.call)
                    errs.push(where + ": action without run or call");
                if (k === "choice" && !(r.options && r.options.length))
                    errs.push(where + ": choice without options");
                if (k === "slider" && (r.min === undefined || r.max === undefined))
                    errs.push(where + ": slider without min and max");
                var key = keyOf(r);
                if (key) {
                    if (seen[key])
                        errs.push(where + ": " + key + " is also at " + seen[key]);
                    seen[key] = where;
                    if (!r.label)
                        errs.push(where + ": needs a label");
                }
            }
        }
    }
    return errs;
}

// ---- the old Settings' page names ---------------------------------------------------------
// Everything that opened the old window by page (the bar, IPC `settings openWith <tab>`,
// launcher actions, dms:// links) lands in the section that holds those settings now.
var OLD_PAGES = {
    network: "network", network_status: "network", network_wifi: "network", network_ethernet: "network",
    network_vpn: "network", network_cellular: "network", bluetooth: "bluetooth",
    sound_media: "sound", audio: "sound", sounds: "sound", media_player: "sound",
    displays: "displays", display_config: "displays", display_gamma: "displays", display_widgets: "displays",
    personalization: "appearance", theme: "appearance", theme_apps: "appearance", palette_inject: "appearance",
    wallpaper: "appearance", wallpaper_cycling: "appearance", theme_schedule: "appearance", theme_surfaces: "appearance",
    surface_shadows: "appearance", typography: "appearance",
    dankbar: "desktop", dankbar_settings: "desktop", dankbar_appearance: "desktop", dankbar_widgets: "desktop",
    dankbar_dot: "desktop", bar_widget: "desktop", compositor_layout: "desktop", window_rules: "desktop",
    desktop_widgets: "desktop", desktop_widget: "desktop", dank_dash: "desktop", dock: "desktop",
    dock_general: "desktop", dock_widgets: "desktop", dock_appearance: "desktop", dock_advanced: "desktop",
    notifications: "notifications", notification_rules: "notifications", osd: "notifications",
    input: "input", keyboard: "input", mouse_touchpad: "input", keybinds: "input",
    launcher: "beacon", plugins: "beacon", plugins_manage: "beacon",
    power_battery: "power", power_sleep: "power", battery: "power",
    user_accounts: "lock", lock_screen: "lock", greeter: "lock", greeter_auth: "lock", users: "lock", user_create: "lock",
    security_accounts: "security", clipboard: "security", wellbeing: "security",
    applications: "apps", default_apps: "apps", autostart: "apps", running_apps: "apps", multiplexers: "beacon",
    date_time_region: "system", locale: "system", time_weather: "system", weather: "system", system: "system",
    updater: "system", updater_changelog: "system", about: "system", printers: "system"
};

// "sound", "sound/advanced", an old page name ("network_wifi"), or a plugin's page
// ("plugin:<id>") -> {section, page}. Unknown: the first section.
function resolve(sections, name) {
    name = String(name || "");
    var parts = name.split("/");
    if (parts[0] === "spotlight")   // Beacon's section had this id before
        parts[0] = "beacon";
    if (sectionById(sections, parts[0]))
        return { section: parts[0], page: parts[1] && (sectionById(sections, parts[0]).pages || {})[parts[1]] ? parts[1] : "" };
    if (name.indexOf("plugin:") === 0) {
        // Its own page (a plugin's [[settings_page]]) when it has one, else the plugins list.
        var sp = sectionById(sections, "beacon");
        var pid = "plugin-" + name.slice(7);
        return { section: "beacon", page: sp && (sp.pages || {})[pid] ? pid : "" };
    }
    if (OLD_PAGES[name] && sectionById(sections, OLD_PAGES[name]))
        return { section: OLD_PAGES[name], page: "" };
    return { section: sections.length ? sections[0].id : "", page: "" };
}
