.pragma library
// Archelon notifications and on-screen indicators: the thinking, no QML (tested in Node by
// tests/notifications.mjs). Where cards go, how popups group, what the centre lists, and
// what an indicator shows.

// SettingsData.Position: 0 top right, 1 bottom left, 2 top left, 3 bottom right, 4 top
// centre, 5 bottom centre, 6 left centre, 7 right centre. Notifications also use -1 for top
// centre. h and v: -1 start, 0 centre, 1 end.
function spot(pos) {
    switch (pos) {
    case -1: case 4: return { h: 0, v: -1 };
    case 1: return { h: -1, v: 1 };
    case 2: return { h: -1, v: -1 };
    case 3: return { h: 1, v: 1 };
    case 5: return { h: 0, v: 1 };
    case 6: return { h: -1, v: 0 };
    case 7: return { h: 1, v: 0 };
    default: return { h: 1, v: -1 };
    }
}

// Indicators at the left or right centre stand up.
function vertical(pos) {
    return pos === 6 || pos === 7;
}

// Keep the cards this screen shows in step with the service's visible list: drop what's
// gone, add what's new (only when this screen takes new ones), keep the order of arrival.
function sync(shown, incoming, acceptNew) {
    const kept = shown.filter(w => incoming.indexOf(w) >= 0);
    if (!acceptNew)
        return kept;
    return kept.concat(incoming.filter(w => kept.indexOf(w) < 0));
}

// Popups in stacks: one stack per app, in order of each app's newest card (newest first).
// items: [{key, ...}] oldest first, as they arrived.
function stacks(items) {
    const byKey = {};
    const order = [];
    for (const it of items) {
        const k = (it.key || "").toLowerCase();
        if (!byKey[k]) {
            byKey[k] = { key: k, items: [] };
            order.push(byKey[k]);
        }
        byKey[k].items.unshift(it);   // newest first within a stack
    }
    order.sort((a, b) => items.indexOf(b.items[0]) - items.indexOf(a.items[0]));
    return order;
}

// The centre's list: what's still live (it can be acted on) plus the kept history,
// one group per app, newest group first, newest first inside. A live notification that is
// also in the history shows once, as live.
// live: [{source, time, app, ...}]; history: [{id, sourceNotificationId, timestamp, appName, ...}]
function centre(live, history) {
    const seen = {};
    const all = [];
    for (const n of live) {
        seen[n.source + "@" + n.time] = true;
        all.push(Object.assign({ live: true }, n));
    }
    for (const h of history || []) {
        if (seen[h.sourceNotificationId + "@" + h.timestamp])
            continue;
        all.push({
            live: false, id: h.id, source: h.sourceNotificationId, time: h.timestamp,
            app: h.appName || "App", desktopEntry: h.desktopEntry || "", key: (h.desktopEntry || h.appName || "app").toLowerCase(),
            appIcon: h.appIcon || "", image: h.image || "", summary: h.summary || "",
            body: h.htmlBody || h.body || "", urgency: h.urgency === undefined ? 1 : h.urgency
        });
    }
    all.sort((a, b) => b.time - a.time);
    const groups = {};
    const out = [];
    for (const n of all) {
        const k = (n.key || n.app || "app").toLowerCase();
        if (!groups[k]) {
            groups[k] = { key: k, app: n.app, appIcon: n.appIcon, items: [] };
            out.push(groups[k]);
        }
        groups[k].items.push(n);
    }
    return out;
}

// "now", "5m", "14:05", "Mon 14:05", by how long ago `t` (ms) was.
function ago(t, now, h24) {
    const mins = Math.floor((now - t) / 60000);
    if (mins < 1)
        return "now";
    if (mins < 60)
        return mins + "m";
    const d = new Date(t), n = new Date(now);
    const hh = d.getHours(), mm = String(d.getMinutes()).padStart(2, "0");
    const clock = h24 ? String(hh).padStart(2, "0") + ":" + mm
                      : ((hh % 12) || 12) + ":" + mm + (hh < 12 ? " am" : " pm");
    const sameDay = d.getFullYear() === n.getFullYear() && d.getMonth() === n.getMonth() && d.getDate() === n.getDate();
    if (sameDay)
        return clock;
    if (now - t < 6 * 86400000)
        return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.getDay()] + " " + clock;
    return d.getDate() + " " + ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][d.getMonth()];
}

// Rich text as the spec allows (b, i, u, a, br; the service already drops <img>): anything
// else is stripped of its tags. Plain text is escaped and keeps its line breaks.
function richBody(body) {
    body = body || "";
    if (!/<\/?[a-z][\s\S]*>/i.test(body))
        return body.replace(/&(?![a-z#0-9]+;)/gi, "&amp;").replace(/</g, "&lt;").replace(/\n/g, "<br>");
    return body.replace(/<(\/?)([a-z0-9]+)([^>]*)>/gi, (m, slash, tag, rest) => {
        tag = tag.toLowerCase();
        if (["b", "i", "u", "br", "p", "strong", "em", "code"].indexOf(tag) >= 0)
            return "<" + slash + tag + ">";
        if (tag === "a") {
            const href = /href\s*=\s*["']([^"']*)["']/i.exec(rest);
            return slash ? "</a>" : '<a href="' + (href ? href[1].replace(/"/g, "&quot;") : "") + '">';
        }
        return "";
    });
}

// A level as a whole percentage of its range.
function percent(value, min, max) {
    if (!(max > min))
        return 0;
    return Math.max(0, Math.min(100, Math.round((value - min) / (max - min) * 100)));
}

// The bar's fill, 0..1 (volume can go over 100 %: the fill stops at full).
function fill(value, min, max) {
    if (!(max > min))
        return 0;
    return Math.max(0, Math.min(1, (value - min) / (max - min)));
}

// Volume's icon by level.
function volumeIcon(percent, muted) {
    if (muted || percent <= 0)
        return "volume_off";
    if (percent < 34)
        return "volume_mute";
    if (percent < 67)
        return "volume_down";
    return "volume_up";
}

// Power profiles (PowerProfiles: 0 power saver, 1 balanced, 2 performance) in words.
function profileLabel(profile) {
    return ["Power saver", "Balanced", "Performance"][profile] || "Balanced";
}

// "Workspace 3", "Workspace 3: web", or the name alone.
function workspaceLabel(ws) {
    if (!ws)
        return "";
    const name = String(ws.name === undefined || ws.name === null ? "" : ws.name).trim();
    const num = ws.idx > 0 ? ws.idx : (typeof ws.id === "number" && ws.id > 0 ? ws.id : null);
    if (num !== null)
        return name && name !== String(num) ? "Workspace " + num + ": " + name : "Workspace " + num;
    return name || "Workspace";
}

// The steps that turn a ListModel holding `old` keys into one holding `next` keys, so a
// ListView animates only what changed: [{op: "remove", at}, {op: "move", from, to},
// {op: "insert", at, key}], applied in order.
function plan(old, next) {
    const ops = [];
    const cur = old.slice();
    for (let i = cur.length - 1; i >= 0; i--) {
        if (next.indexOf(cur[i]) < 0) {
            ops.push({ op: "remove", at: i });
            cur.splice(i, 1);
        }
    }
    for (let i = 0; i < next.length; i++) {
        if (cur[i] === next[i])
            continue;
        const from = cur.indexOf(next[i]);
        if (from >= 0) {
            ops.push({ op: "move", from: from, to: i });
            cur.splice(i, 0, cur.splice(from, 1)[0]);
        } else {
            ops.push({ op: "insert", at: i, key: next[i] });
            cur.splice(i, 0, next[i]);
        }
    }
    return ops;
}
