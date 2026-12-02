.pragma library

// Window rules the shell keeps in ~/.config/hypr/dms/windowrules.lua (Hyprland Lua config),
// as a list of rule objects: { id, name, enabled, matchCriteria: { appId, title, ... },
// actions: { openFloating, opacity, workspace, ... } }.
//
// Each rule is written as
//   -- RULE: id=<id>, name=<name>
//   -- RULE-JSON: {"id":...}          (the rule exactly, so nothing is lost on a rewrite)
//   hl.window_rule({ name = "<id>", match = { class = "..." }, float = true })
// Files written earlier by DMS (`-- DMS-RULE:` headers, no JSON line) are read back from
// their hl.window_rule table.

const HEADER = "-- Window rules, written by Archelon Settings (Desktop › Window rules).\n" + "-- Edit them there; hand edits to this file are overwritten. Your own rules: user/rules.lua\n";

// rule action -> Hyprland window rule effect
const FLAG_EFFECTS = {
    openMaximized: "maximize",
    openFullscreen: "fullscreen",
    pin: "pin",
    opaque: "opaque",
    focusOnActivate: "focus_on_activate",
    noBlur: "no_blur",
    noShadow: "no_shadow",
    noAnim: "no_anim",
    noFocus: "no_focus",
    noDim: "no_dim",
    center: "center"
};
const STRING_EFFECTS = {
    workspace: "workspace",
    monitor: "monitor",
    borderColor: "border_color",
    suppressEvent: "suppress_event",
    tag: "tag",
    animation: "animation",
    idleInhibit: "idle_inhibit"
};

function luaString(s) {
    return JSON.stringify(String(s ?? ""));
}

function num(v) {
    const n = Number(v);
    return isFinite(n) ? n : null;
}

function pair(a, b) {
    const x = num(a), y = num(b);
    return x !== null && y !== null ? x + " " + y : null;
}

// The hl.window_rule({...}) call for one rule.
function ruleLua(rule) {
    const m = rule.matchCriteria || {};
    const a = rule.actions || {};
    const match = [];
    if (m.appId)
        match.push("class = " + luaString(m.appId));
    if (m.title)
        match.push("title = " + luaString(m.title));
    if (m.initialClass)
        match.push("initial_class = " + luaString(m.initialClass));
    if (m.initialTitle)
        match.push("initial_title = " + luaString(m.initialTitle));
    if (typeof m.xwayland === "boolean")
        match.push("xwayland = " + m.xwayland);
    const parts = ["name = " + luaString(rule.id), "match = { " + match.join(", ") + " }"];
    if (rule.enabled === false)
        parts.push("enabled = false");
    if (a.openFloating === true)
        parts.push("float = true");
    else if (a.openFloating === false)
        parts.push("tile = true");
    for (const k in FLAG_EFFECTS)
        if (a[k] === true)
            parts.push(FLAG_EFFECTS[k] + " = true");
    for (const k in STRING_EFFECTS)
        if (a[k] !== undefined && a[k] !== null && String(a[k]) !== "")
            parts.push(STRING_EFFECTS[k] + " = " + luaString(a[k]));
    if (a.opacity !== undefined && a.opacity !== null && a.opacity !== "" && num(a.opacity) !== null)
        parts.push("opacity = " + luaString(String(num(a.opacity))));
    if (a.cornerRadius !== undefined && num(a.cornerRadius) !== null)
        parts.push("rounding = " + Math.round(num(a.cornerRadius)));
    const size = pair(a.sizeWidth, a.sizeHeight);
    if (size)
        parts.push("size = " + luaString(size));
    const move = pair(a.moveX, a.moveY);
    if (move)
        parts.push("move = " + luaString(move));
    const minSize = pair(a.minWidth, a.minHeight);
    if (minSize)
        parts.push("min_size = " + luaString(minSize));
    const maxSize = pair(a.maxWidth, a.maxHeight);
    if (maxSize)
        parts.push("max_size = " + luaString(maxSize));
    return "hl.window_rule({ " + parts.join(", ") + " })";
}

function clean(rule) {
    const out = {
        id: String(rule.id),
        name: rule.name || String(rule.id),
        enabled: rule.enabled !== false,
        matchCriteria: rule.matchCriteria || {},
        actions: rule.actions || {}
    };
    if (rule.excludes && rule.excludes.length)
        out.excludes = rule.excludes;
    return out;
}

function render(rules) {
    let text = HEADER;
    for (const r of rules) {
        const rule = clean(r);
        const header = "-- RULE: id=" + rule.id + ", name=" + String(rule.name).replace(/\n/g, " ");
        text += "\n" + header + "\n-- RULE-JSON: " + JSON.stringify(rule) + "\n" + ruleLua(rule) + "\n";
    }
    return text;
}

// ---- reading -------------------------------------------------------------------------

// A Lua table constructor (strings, numbers, booleans, nested tables) -> JS object.
function parseLuaTable(src, start) {
    let i = start;
    function ws() {
        for (;;) {
            while (i < src.length && /\s/.test(src[i]))
                i++;
            if (src.startsWith("--", i)) {
                while (i < src.length && src[i] !== "\n")
                    i++;
                continue;
            }
            return;
        }
    }
    function str() {
        const q = src[i++];
        let s = "";
        while (i < src.length && src[i] !== q) {
            if (src[i] === "\\") {
                const c = src[i + 1];
                i += 2;
                s += c === "n" ? "\n" : c === "t" ? "\t" : c;
            } else {
                s += src[i++];
            }
        }
        i++;
        return s;
    }
    function value() {
        ws();
        const c = src[i];
        if (c === "{")
            return table();
        if (c === '"' || c === "'")
            return str();
        const m = /^(true|false|nil|-?[0-9.]+(?:e-?[0-9]+)?)/.exec(src.slice(i, i + 40));
        if (!m)
            throw new Error("unexpected '" + c + "' at " + i);
        i += m[0].length;
        if (m[0] === "true")
            return true;
        if (m[0] === "false")
            return false;
        if (m[0] === "nil")
            return null;
        return Number(m[0]);
    }
    function table() {
        i++; // {
        const obj = {};
        const arr = [];
        for (;;) {
            ws();
            if (src[i] === "}") {
                i++;
                break;
            }
            let key = null;
            const km = /^([A-Za-z_][A-Za-z0-9_]*)\s*=(?!=)/.exec(src.slice(i, i + 80));
            if (km) {
                key = km[1];
                i += km[0].length;
            } else if (src[i] === "[") {
                i++;
                key = value();
                ws();
                i++; // ]
                ws();
                i++; // =
            }
            const v = value();
            if (key === null)
                arr.push(v);
            else
                obj[key] = v;
            ws();
            if (src[i] === "," || src[i] === ";")
                i++;
        }
        return arr.length && !Object.keys(obj).length ? arr : obj;
    }
    const v = table();
    return { value: v, end: i };
}

function splitPair(s) {
    const p = String(s).trim().split(/\s+/);
    return p.length === 2 ? [num(p[0]), num(p[1])] : null;
}

// hl.window_rule table -> rule object
function ruleFromTable(t, id, name) {
    const m = t.match || {};
    const match = {};
    if (m.class)
        match.appId = m.class;
    if (m.title)
        match.title = m.title;
    if (m.initial_class)
        match.initialClass = m.initial_class;
    if (m.initial_title)
        match.initialTitle = m.initial_title;
    if (typeof m.xwayland === "boolean")
        match.xwayland = m.xwayland;
    const a = {};
    if (t.float === true)
        a.openFloating = true;
    if (t.tile === true)
        a.openFloating = false;
    for (const k in FLAG_EFFECTS)
        if (t[FLAG_EFFECTS[k]] === true)
            a[k] = true;
    for (const k in STRING_EFFECTS)
        if (t[STRING_EFFECTS[k]] !== undefined && t[STRING_EFFECTS[k]] !== null)
            a[k] = String(t[STRING_EFFECTS[k]]);
    if (t.opacity !== undefined && num(String(t.opacity).split(/\s+/)[0]) !== null)
        a.opacity = num(String(t.opacity).split(/\s+/)[0]);
    if (t.rounding !== undefined && num(t.rounding) !== null)
        a.cornerRadius = num(t.rounding);
    const pairs = [["size", "sizeWidth", "sizeHeight"], ["move", "moveX", "moveY"], ["min_size", "minWidth", "minHeight"], ["max_size", "maxWidth", "maxHeight"]];
    for (const [key, w, h] of pairs) {
        const p = t[key] !== undefined ? splitPair(t[key]) : null;
        if (p && p[0] !== null && p[1] !== null) {
            a[w] = p[0];
            a[h] = p[1];
        }
    }
    return {
        id: id || t.name || "",
        name: name || t.name || id || "Rule",
        enabled: t.enabled !== false,
        matchCriteria: match,
        actions: a
    };
}

function parse(text, source) {
    const rules = [];
    const lines = String(text || "").split("\n");
    let pending = null; // { id, name, json }
    let offset = 0;
    const src = String(text || "");
    for (let n = 0; n < lines.length; n++) {
        const line = lines[n];
        const lineStart = offset;
        offset += line.length + 1;
        const head = /^--\s*(?:DMS-)?RULE:\s*id=([^,]*),\s*name=(.*)$/.exec(line.trim());
        if (head) {
            pending = { id: head[1].trim(), name: head[2].trim(), json: null };
            continue;
        }
        const js = /^--\s*RULE-JSON:\s*(\{.*\})\s*$/.exec(line.trim());
        if (js && pending) {
            try {
                pending.json = JSON.parse(js[1]);
            } catch (e) {
                pending.json = null;
            }
            continue;
        }
        const call = line.indexOf("hl.window_rule(");
        if (call < 0 || line.trim().startsWith("--"))
            continue;
        const brace = src.indexOf("{", lineStart + call);
        let rule = null;
        if (pending && pending.json) {
            rule = clean(pending.json);
        } else {
            try {
                const t = parseLuaTable(src, brace).value;
                rule = ruleFromTable(t, pending ? pending.id : "", pending ? pending.name : "");
            } catch (e) {
                rule = null;
            }
        }
        if (rule && rule.id) {
            if (source)
                rule.source = source;
            rules.push(rule);
        }
        pending = null;
    }
    return rules;
}

// ---- edits (pure: rules in, rules out) -------------------------------------------------

function newId(rules) {
    const taken = {};
    for (const r of rules)
        taken[r.id] = true;
    for (;;) {
        const id = "rule-" + Math.random().toString(36).slice(2, 10);
        if (!taken[id])
            return id;
    }
}

function add(rules, rule) {
    const r = Object.assign({}, rule);
    const out = rules.slice();
    const at = r.id ? out.findIndex(x => x.id === r.id) : -1;
    if (!r.id)
        r.id = newId(rules);
    if (at >= 0)
        out[at] = clean(r);
    else
        out.push(clean(r));
    return out;
}

function update(rules, id, rule) {
    const at = rules.findIndex(x => x.id === id);
    if (at < 0)
        throw new Error("no rule " + id);
    const out = rules.slice();
    out[at] = clean(Object.assign({}, rules[at], rule, { id: id }));
    return out;
}

function remove(rules, id) {
    return rules.filter(r => r.id !== id);
}

function reorder(rules, ids) {
    const byId = {};
    for (const r of rules)
        byId[r.id] = r;
    const out = [];
    for (const id of ids)
        if (byId[id]) {
            out.push(byId[id]);
            delete byId[id];
        }
    for (const r of rules)
        if (byId[r.id])
            out.push(r);
    return out;
}
