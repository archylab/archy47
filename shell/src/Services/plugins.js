.pragma library
// Archelon plugins in the shell: the thinking, no QML (tests/plugins.mjs runs it in Node).
// archelon-plugin writes index.json (what each enabled plugin adds: widgets, search
// providers, a Settings page) and `archelon-plugin serve` streams what the widgets show and
// what the searches find; ArchelonPluginHost.qml holds both. This turns them into what the
// bar, the control centre, desktop and lock widgets, Beacon and Settings draw, in
// Archelon's own look: plugins send data, never QML.

// A plugin widget's id, as bar configs and desktop widgets name it: "plugin:<plugin>:<widget>".
var KEY_RE = /^plugin:([a-z][a-z0-9-]{1,39}):([a-z][a-z0-9_-]{0,39})$/;

function isKey(id) {
    return KEY_RE.test(String(id || ""));
}

function parseKey(id) {
    var m = KEY_RE.exec(String(id || ""));
    return m ? { plugin: m[1], id: m[2] } : null;
}

// The widget definitions (index.json "widgets") that go in a place: "bar", "desktop",
// "lock" or "control-center".
function widgetsAt(defs, where) {
    return (defs || []).filter(function (d) { return d && (d.where || []).indexOf(where) >= 0; });
}

function defOf(defs, key) {
    var list = defs || [];
    for (var i = 0; i < list.length; i++)
        if (list[i].key === key)
            return list[i];
    return null;
}

function clamp01(v) {
    return Math.max(0, Math.min(1, v));
}

// How a step or a row stands: "ok", "busy", "bad" or "idle" (anything else is idle).
var STATES = ["ok", "busy", "bad", "idle"];
function state(s) {
    return STATES.indexOf(s) >= 0 ? s : "idle";
}

// A widget's steps: the stages of something in order, each a state (the card draws them
// as a strip of segments).
function steps(list) {
    return Array.isArray(list) ? list.map(state) : [];
}

// A widget's rows: lines on its card, each {text, detail, icon, state, open, steps}.
// Without an icon a row shows its state's; `open` (a link) makes it clickable; its own
// steps are a small strip beside its detail.
var STATE_ICONS = { ok: "check_circle", busy: "progress_activity", bad: "error", idle: "radio_button_unchecked" };
function rows(list) {
    if (!Array.isArray(list))
        return [];
    return list.filter(function (r) { return r && typeof r.text === "string" && r.text; }).map(function (r) {
        var st = r.state ? state(r.state) : "";
        return { text: r.text, detail: typeof r.detail === "string" ? r.detail : "", state: st,
                 icon: r.icon || STATE_ICONS[st] || "", busy: st === "busy" && !r.icon, open: !!r.open,
                 steps: steps(r.steps) };
    });
}

// How many of a card's rows to draw in `height` at `rowHeight` each. When they don't all
// fit, the last line says how many more there are; when that would leave fewer than two
// of them, 0: the card shows its text instead (and the rows' states as its strip).
function rowsShown(count, height, rowHeight) {
    var fit = Math.floor(height / rowHeight);
    if (count <= fit)
        return count;
    return fit >= 3 ? fit - 1 : 0;
}

// The strip at a card's foot: its steps, or, when its rows aren't drawn, their states.
function strip(face, listed) {
    if (face.steps.length)
        return face.steps;
    if (listed || face.rows.length < 2)
        return [];
    return face.rows.map(function (r) { return r.state || "idle"; });
}

// What a widget shows: its definition's title and icon, under what its update last
// returned ({text, icon, title, tooltip, value, on, urgent, hidden, steps, rows, mark}). `value`
// is -1 when it has no level. Text that is figures (a time, a percentage) is drawn in the mono font.
function face(def, data, error) {
    var d = data || {};
    var text = typeof d.text === "string" ? d.text : "";
    return {
        title: d.title || (def && def.title) || "",
        icon: d.icon || (def && def.icon) || "extension",
        text: text,
        tooltip: d.tooltip || "",
        value: typeof d.value === "number" && isFinite(d.value) ? clamp01(d.value) : -1,
        on: !!d.on,
        urgent: !!d.urgent,
        hidden: !!d.hidden,
        steps: steps(d.steps),
        rows: rows(d.rows),
        mark: typeof d.mark === "string" ? d.mark : "",
        error: error || "",
        mono: /\d/.test(text) && /^[\d\s:.,%+\-\/]+$/.test(text)
    };
}

// The control centre's tiles for plugin widgets there (QuickTile's tile shape), skipping
// hidden ones. data: key -> what it last showed.
function tiles(defs, data) {
    var out = [];
    var list = widgetsAt(defs, "control-center");
    for (var i = 0; i < list.length; i++) {
        var f = face(list[i], (data || {})[list[i].key]);
        if (f.hidden)
            continue;
        out.push({ id: list[i].key, title: f.title, icon: f.icon, on: f.on,
                   sub: f.text || (f.on ? "On" : "Off"), busy: false, plugin: list[i].plugin });
    }
    return out;
}

// The entry the bar's widget pickers show for a plugin widget (BarWidgetCatalog's shape).
function catalogEntry(def) {
    return { id: def.key, text: def.title, icon: def.icon || "extension",
             description: "From the " + def.pluginName + " plugin", plugin: def.plugin };
}

// ---- Beacon --------------------------------------------------------------------------
// Whether a provider takes this query: one with a prefix only "<prefix> …".
function prefixed(provider, query) {
    var q = String(query || "").trim().toLowerCase();
    return !!provider.prefix && q.indexOf(provider.prefix + " ") === 0;
}

// Beacon's rows for what the providers found for `query` (results: provider key ->
// {query, results}; older answers, for other text, are left out). A group per provider,
// headed by its name. `first`: providers whose prefix was typed (they go on top);
// `rest`: the others (after the usual results).
function resultRows(providers, results, query) {
    var q = String(query || "").trim();
    var first = [], rest = [];
    var list = providers || [];
    for (var i = 0; i < list.length; i++) {
        var p = list[i];
        var got = (results || {})[p.key];
        if (!got || got.query !== q || !(got.results || []).length)
            continue;
        var out = prefixed(p, q) ? first : rest;
        out.push({ type: "header", title: p.name || p.pluginName });
        for (var j = 0; j < got.results.length; j++) {
            var r = got.results[j];
            out.push({ type: "item", title: r.title, subtitle: r.subtitle || p.pluginName, icon: r.icon || p.icon || "extension",
                       tag: "plugin", hint: r.action ? "↵ run" : r.copy ? "↵ copy" : "", kind: "pluginResult",
                       id: p.key + "#" + j, plugin: p.plugin, action: r.action || "", args: r.args || [], copy: r.copy || "" });
        }
    }
    return { first: first, rest: rest };
}

// ---- Settings ---------------------------------------------------------------------------
// A plugin's settings in Settings rows: "plugin:<id>:<name>" (stored in archelon-plugin's
// state.json, written with `archelon-plugin set`).
function settingKey(pid, name) {
    return "plugin:" + pid + ":" + name;
}

function pageId(pid) {
    return "plugin-" + pid;
}

// The value of one plugin setting: yours (state.json "settings") or its default.
function settingValue(state, plugin, name) {
    var mine = ((state && state.settings) || {})[plugin.id] || {};
    if (mine[name] !== undefined)
        return mine[name];
    var spec = (plugin.settings || {})[name];
    return spec ? spec["default"] : undefined;
}

function whenKey(pid, w) {
    var m = /^(!?)([A-Za-z_][A-Za-z0-9_]*)(.*)$/.exec(String(w || ""));
    return m ? m[1] + settingKey(pid, m[2]) + m[3] : w;
}

// A plugin's [[settings_page]] rows as Settings rows (SCHEMA.md).
function pageRows(plugin) {
    var pid = plugin.id, specs = plugin.settings || {};
    var out = [];
    var rows = plugin.settingsPage || [];
    for (var i = 0; i < rows.length; i++) {
        var r = rows[i], row = null;
        var name = r.toggle || r.slider || r.choice || r.text;
        var spec = name ? specs[name] || {} : {};
        var label = r.label || spec.label || (name ? name.replace(/_/g, " ") : "");
        if (r.group !== undefined)
            row = { group: r.group };
        else if (r.toggle !== undefined)
            row = { toggle: settingKey(pid, name), label: label };
        else if (r.slider !== undefined)
            row = { slider: settingKey(pid, name), label: label,
                    min: r.min !== undefined ? r.min : spec.min, max: r.max !== undefined ? r.max : spec.max,
                    step: r.step !== undefined ? r.step : (spec.type === "int" ? 1 : 0.1) };
        else if (r.choice !== undefined)
            row = { choice: settingKey(pid, name), label: label,
                    options: (spec.choices || []).map(function (c, j) { return [c, (r.labels || [])[j] || c]; }) };
        else if (r.text !== undefined)
            row = { text: settingKey(pid, name), label: label };
        else if (r.action !== undefined)
            row = { action: r.action, run: r.run };
        else if (r.info !== undefined)
            row = { info: r.info };
        if (!row)
            continue;
        ["hint", "unit", "placeholder", "confirm", "icon"].forEach(function (k) {
            if (r[k] !== undefined)
                row[k] = r[k];
        });
        if (r.when)
            row.when = whenKey(pid, r.when);
        out.push(row);
    }
    return out;
}

// Settings' sections with each enabled plugin's page added to Beacon & Plugins (as
// page "plugin-<id>"), so they open, show, search and save like any other page.
function withPluginPages(sections, index) {
    var plugins = ((index && index.plugins) || []).filter(function (p) {
        return p.enabled && (p.settingsPage || []).length;
    });
    if (!plugins.length)
        return sections;
    return sections.map(function (sec) {
        if (sec.id !== "beacon")
            return sec;
        var pages = Object.assign({}, sec.pages || {});
        plugins.forEach(function (p) {
            pages[pageId(p.id)] = { title: p.name || p.id, rows: pageRows(p) };
        });
        return Object.assign({}, sec, { pages: pages });
    });
}

// What PluginList says a plugin adds, beyond Beacon entries and shortcuts.
var PLACES = { "bar": "the bar", "desktop": "the desktop", "lock": "the lock screen", "control-center": "the control centre" };

function contributions(p) {
    var out = [];
    (p.widgets || []).forEach(function (w) {
        out.push("Widget “" + w.title + "” for " + (w.where || []).map(function (x) { return PLACES[x] || x; }).join(", "));
    });
    (p.providers || []).forEach(function (s) {
        out.push("Beacon results" + (s.prefix ? " when you type “" + s.prefix + " …”" : " as you type"));
    });
    return out;
}
