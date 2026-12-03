.pragma library
// Mission Control's thinking, with no QML in it (tests/missioncontrol.mjs runs it in Node).

// Lay `wins` ([{x, y, w, h}] in screen coordinates) out in rows inside `area` ({x, y, w, h}),
// each kept to its own shape, none larger than it really is, `gap` apart. Windows keep
// their order on screen: left to right, top to bottom. Returns one {x, y, w, h} per window,
// in the order given. `most`: the largest a window may be drawn, as a share of its real
// size (below 1, so a screen of tiled windows visibly spreads out instead of staying put).
function layout(wins, area, gap, most) {
    const n = wins.length;
    if (n === 0 || area.w <= 0 || area.h <= 0)
        return [];
    gap = gap === undefined ? 24 : gap;
    most = most === undefined ? 1 : most;
    // Reading order: by row band, then left to right.
    const order = wins.map((w, i) => i).sort((a, b) => {
        const A = wins[a], B = wins[b];
        const ay = A.y + A.h / 2, by = B.y + B.h / 2;
        if (Math.abs(ay - by) > Math.min(A.h, B.h) / 2)
            return ay - by;
        return (A.x + A.w / 2) - (B.x + B.w / 2);
    });
    let best = null;
    for (let rows = 1; rows <= n; rows++) {
        // Even rows: the first ones take the extra window.
        const per = [];
        let left = n;
        for (let r = 0; r < rows; r++) {
            const k = Math.ceil(left / (rows - r));
            per.push(k);
            left -= k;
        }
        // At scale 1 each row is its windows' widths; the tallest in a row sets its height.
        // Pick the scale that fits every row across and all of them down.
        let i = 0, s = most;
        const rowsOf = [];
        let totalH = 0;
        for (const k of per) {
            const items = order.slice(i, i + k);
            i += k;
            const width = items.reduce((t, j) => t + Math.max(1, wins[j].w), 0);
            const height = Math.max.apply(null, items.map(j => Math.max(1, wins[j].h)));
            s = Math.min(s, (area.w - gap * (k - 1)) / width);
            rowsOf.push({ items: items, width: width, height: height });
            totalH += height;
        }
        s = Math.min(s, (area.h - gap * (rows - 1)) / totalH);
        if (s <= 0)
            continue;
        if (!best || s > best.s * 1.0001)
            best = { s: s, rows: rowsOf };
    }
    if (!best)
        return wins.map(() => ({ x: area.x, y: area.y, w: 0, h: 0 }));
    const s = best.s;
    const out = new Array(n);
    const blockH = best.rows.reduce((t, r) => t + r.height * s, 0) + gap * (best.rows.length - 1);
    let y = area.y + (area.h - blockH) / 2;
    for (const row of best.rows) {
        const rowW = row.width * s + gap * (row.items.length - 1);
        let x = area.x + (area.w - rowW) / 2;
        for (const j of row.items) {
            const w = Math.max(1, wins[j].w) * s, h = Math.max(1, wins[j].h) * s;
            out[j] = { x: x, y: y + (row.height * s - h) / 2, w: w, h: h };
            x += w + gap;
        }
        y += row.height * s + gap;
    }
    return out;
}

// From slot `from` (-1: none yet), the nearest slot that lies `dir` ("left", "right",
// "up", "down") of it; none that way: stays. With none picked, the first.
function nearest(slots, from, dir) {
    if (!slots.length)
        return -1;
    if (from < 0 || from >= slots.length)
        return 0;
    const c = r => ({ x: r.x + r.w / 2, y: r.y + r.h / 2 });
    const a = c(slots[from]);
    let best = from, bestD = Infinity;
    slots.forEach((r, i) => {
        if (i === from)
            return;
        const b = c(r), dx = b.x - a.x, dy = b.y - a.y;
        const ok = dir === "left" ? dx < -1 : dir === "right" ? dx > 1 : dir === "up" ? dy < -1 : dy > 1;
        if (!ok)
            return;
        // Along the way counts once, across it twice: stay in the row or column.
        const d = dir === "left" || dir === "right" ? Math.abs(dx) + 2 * Math.abs(dy) : Math.abs(dy) + 2 * Math.abs(dx);
        if (d < bestD) {
            bestD = d;
            best = i;
        }
    });
    return best;
}

// Between two rectangles, `t` of the way (0 → a, 1 → b).
function mix(a, b, t) {
    return { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, w: a.w + (b.w - a.w) * t, h: a.h + (b.h - a.h) * t };
}

// A workspace number no workspace has yet, after every one there is.
function newWorkspaceId(ids) {
    let top = 0;
    for (const id of ids)
        if (id > top)
            top = id;
    return top + 1;
}

// One line from the 3-finger swipe (config/hypr/user/input.lua writes it to a file the shell
// watches). The shell reads that file after the fact, so a fast swipe overwrites lines it
// never sees: every line stands on its own.
//   "open 0.25" / "close 0.75"  a swipe up / down is under way, this far open (0..1)
//   "done open 1"               a swipe up ended: 1 = it went (open), 0 = it fell back
//   "done close 1"              a swipe down ended: 1 = it went (closed), 0 = it fell back
// `st`: {open, tracking, fingers}. Returns the next one, with `settle: true` when the
// windows should glide the rest of the way open on their own.
function hear(st, line) {
    const w = String(line || "").trim().split(/\s+/);
    const s = { open: st.open, tracking: st.tracking, fingers: st.fingers, settle: false };
    if ((w[0] === "open" || w[0] === "close") && w.length === 2) {
        if (!s.tracking) {
            // Already the way this swipe goes: nothing to follow.
            if (w[0] === "open" ? s.open : !s.open)
                return s;
            s.tracking = true;
            s.open = true;
        }
        s.fingers = Math.max(0, Math.min(1, parseFloat(w[1]) || 0));
    } else if (w[0] === "done" && w.length === 3) {
        const opening = w[1] === "open", went = w[2] === "1";
        if (s.tracking) {
            s.tracking = false;
            if (opening === went)
                s.settle = true;
            else
                s.open = false;
        } else if (went) {
            // The whole swipe came and went between two reads: open or close it now.
            s.open = opening;
        }
    }
    return s;
}
