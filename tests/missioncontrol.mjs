// Mission Control's layout (shell/src/Modules/ArchelonMissionControl/mc.js).
// Run: node tests/missioncontrol.mjs (from the repo root)
import { readFileSync } from "node:fs";
const src = readFileSync(new URL("../shell/src/Modules/ArchelonMissionControl/mc.js", import.meta.url), "utf8").replace(".pragma library", "");
const mc = new Function(src + "; return { layout, mix, newWorkspaceId, nearest, hear };")();
let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (!ok) fails++;
  console.log(ok ? `  ok    ${label}` : `  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`);
}
const area = { x: 0, y: 200, w: 1600, h: 800 };
const inside = r => r.x >= area.x - 0.01 && r.y >= area.y - 0.01 && r.x + r.w <= area.x + area.w + 0.01 && r.y + r.h <= area.y + area.h + 0.01;
const overlap = (a, b) => a.x < b.x + b.w - 0.01 && b.x < a.x + a.w - 0.01 && a.y < b.y + b.h - 0.01 && b.y < a.y + a.h - 0.01;

console.log("== nothing");
expect("no windows: nothing to lay out", mc.layout([], area, 24), []);

console.log("== one small window");
const one = mc.layout([{ x: 100, y: 100, w: 400, h: 300 }], area, 24);
expect("never made larger than it is", [one[0].w, one[0].h], [400, 300]);
expect("in the middle of the area", [one[0].x, one[0].y], [600, 450]);

console.log("== two tiled halves");
const halves = mc.layout([{ x: 960, y: 40, w: 950, h: 1030 }, { x: 10, y: 40, w: 950, h: 1030 }], area, 24);
expect("both inside the area", halves.every(inside), true);
expect("side by side, in their order on screen", halves[1].x < halves[0].x, true);
expect("same shape as before", Math.abs(halves[0].w / halves[0].h - 950 / 1030) < 0.001, true);
expect("they don't overlap", overlap(halves[0], halves[1]), false);

console.log("== many windows");
const many = [];
for (let i = 0; i < 7; i++) many.push({ x: (i % 3) * 600, y: 50 + Math.floor(i / 3) * 400, w: 800, h: 500 });
const laid = mc.layout(many, area, 24);
expect("all seven inside the area", laid.every(inside), true);
let any = false;
for (let i = 0; i < 7; i++) for (let j = i + 1; j < 7; j++) if (overlap(laid[i], laid[j])) any = true;
expect("none overlap", any, false);
expect("in more than one row", new Set(laid.map(r => Math.round(r.y))).size > 1, true);

console.log("== a screen of tiled windows spreads out");
const tiled = mc.layout([{ x: 0, y: 0, w: 1600, h: 1000 }], { x: 0, y: 0, w: 1600, h: 1000 }, 24, 0.8);
expect("a window that filled the screen is drawn at most 80% of its size", [tiled[0].w, tiled[0].h], [1280, 800]);

console.log("== keyboard: the nearest window that way");
const grid = [{ x: 0, y: 0, w: 10, h: 10 }, { x: 20, y: 0, w: 10, h: 10 }, { x: 0, y: 20, w: 10, h: 10 }, { x: 20, y: 20, w: 10, h: 10 }];
expect("nothing picked yet: the first", mc.nearest(grid, -1, "right"), 0);
expect("right of the first: the second", mc.nearest(grid, 0, "right"), 1);
expect("down from the second: the fourth", mc.nearest(grid, 1, "down"), 3);
expect("left of the first: stays", mc.nearest(grid, 0, "left"), 0);

console.log("== helpers");
expect("half way between two rectangles", mc.mix({ x: 0, y: 0, w: 10, h: 10 }, { x: 10, y: 20, w: 30, h: 50 }, 0.5), { x: 5, y: 10, w: 20, h: 30 });
expect("a new workspace after the last", mc.newWorkspaceId([1, 4, 2]), 5);
expect("no workspaces: 1", mc.newWorkspaceId([]), 1);

console.log("== the swipe, read after the fact");
const shut = { open: false, tracking: false, fingers: 0 };
const run = (st, lines) => lines.reduce((s, l) => mc.hear(s, l), st);
const pick = s => [s.open, s.tracking, s.fingers, s.settle];
expect("every line seen: follows, then settles open", pick(run(shut, ["open 0.0000", "open 0.3000", "open 0.6000", "done open 1"])), [true, false, 0.6, true]);
expect("the first line missed: still follows", pick(run(shut, ["open 0.4000"])), [true, true, 0.4, false]);
expect("missed lines, then let go short: closed again", pick(run(shut, ["open 0.1000", "done open 0"])), [false, false, 0.1, false]);
expect("only the end seen, it went: opens", pick(run(shut, ["done open 1"])), [true, false, 0, false]);
expect("only the end seen, fell back: stays shut", pick(run(shut, ["done open 0"])), [false, false, 0, false]);
const opened = { open: true, tracking: false, fingers: 1 };
expect("swiping up when open: nothing to follow", pick(run(opened, ["open 0.5000"])), [true, false, 1, false]);
expect("down when open: follows, then closes", pick(run(opened, ["close 0.6000", "done close 1"])), [false, false, 0.6, false]);
expect("down a little when open: settles back open", pick(run(opened, ["close 0.9000", "done close 0"])), [true, false, 0.9, true]);
expect("a short swipe up when open leaves it open", pick(run(opened, ["done open 0"])), [true, false, 1, false]);
expect("down when shut: nothing", pick(run(shut, ["close 0.5000", "done close 1"])), [false, false, 0, false]);
expect("the startup line means nothing", pick(run(shut, ["idle"])), [false, false, 0, false]);

console.log(fails ? `\n${fails} of ${count} failed` : `\nall ${count} passed`);
process.exit(fails ? 1 : 0);
