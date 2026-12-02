// Archelon notifications' thinking (shell/src/Modules/ArchelonNotifications/notif.js), run
// in Node: the same file the shell loads, minus its `.pragma library` line.
// Run: node tests/notifications.mjs (from the repo root)
import { readFileSync } from "node:fs";

const src = readFileSync("shell/src/Modules/ArchelonNotifications/notif.js", "utf8").replace(/^\.pragma library\n/, "");
const N = new Function(src + "\nreturn { spot, vertical, sync, stacks, centre, ago, richBody, percent, fill, volumeIcon, profileLabel, workspaceLabel, plan };")();

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}

console.log("== where cards go");
expect("0 is top right", N.spot(0), { h: 1, v: -1 });
expect("-1 is top centre", N.spot(-1), { h: 0, v: -1 });
expect("2 is top left", N.spot(2), { h: -1, v: -1 });
expect("3 is bottom right", N.spot(3), { h: 1, v: 1 });
expect("1 is bottom left", N.spot(1), { h: -1, v: 1 });
expect("5 is bottom centre", N.spot(5), { h: 0, v: 1 });
expect("4 is top centre", N.spot(4), { h: 0, v: -1 });
expect("6 is left centre", N.spot(6), { h: -1, v: 0 });
expect("7 is right centre", N.spot(7), { h: 1, v: 0 });
expect("unknown falls back to top right", N.spot(42), { h: 1, v: -1 });
expect("left and right centre stand up", [6, 7, 0, 4].map(N.vertical), [true, true, false, false]);

console.log("== which cards a screen shows");
expect("adds new ones when focused", N.sync(["a"], ["a", "b"], true), ["a", "b"]);
expect("keeps only its own when not focused", N.sync(["a"], ["a", "b"], false), ["a"]);
expect("drops the gone, keeps arrival order", N.sync(["a", "b", "c"], ["c", "a", "d"], true), ["a", "c", "d"]);
expect("empty in, empty out", N.sync(["a"], [], true), []);

console.log("== stacks");
const st = N.stacks([{ key: "Mail", n: 1 }, { key: "chat", n: 2 }, { key: "mail", n: 3 }]);
expect("one stack per app, case-blind", st.map(s => s.key), ["mail", "chat"]);
expect("newest first inside a stack", st[0].items.map(i => i.n), [3, 1]);
expect("stack order follows each app's newest", N.stacks([{ key: "a" }, { key: "b" }]).map(s => s.key), ["b", "a"]);

console.log("== the centre");
const live = [{ source: "7", time: 2000, app: "Chat", key: "chat", summary: "hi" }];
const history = [
  { id: "h1", sourceNotificationId: "7", timestamp: 2000, appName: "Chat", summary: "hi" },
  { id: "h2", sourceNotificationId: "5", timestamp: 1000, appName: "Chat", summary: "older" },
  { id: "h3", sourceNotificationId: "6", timestamp: 3000, appName: "Mail", desktopEntry: "org.mail", summary: "new mail" }
];
const g = N.centre(live, history);
expect("groups, newest app first", g.map(x => x.key), ["org.mail", "chat"]);
expect("a live one shows once, as live", g[1].items.map(i => [i.summary, i.live]), [["hi", true], ["older", false]]);
expect("history keeps its id", g[1].items[1].id, "h2");
expect("history without urgency is normal", g[1].items[1].urgency, 1);
expect("no history: just the live ones", N.centre(live, []).map(x => x.items.length), [1]);
expect("nothing at all", N.centre([], null), []);

console.log("== times");
const now = new Date(2026, 10, 30, 18, 42).getTime();
expect("just now", N.ago(now - 20000, now, true), "now");
expect("minutes", N.ago(now - 5 * 60000, now, true), "5m");
expect("earlier today, 24 h", N.ago(new Date(2026, 10, 30, 9, 5).getTime(), now, true), "09:05");
expect("earlier today, 12 h", N.ago(new Date(2026, 10, 30, 14, 5).getTime(), now, false), "2:05 pm");
expect("this week", N.ago(new Date(2026, 10, 28, 8, 0).getTime(), now, true), "Sat 08:00");
expect("long ago", N.ago(new Date(2026, 9, 3, 8, 0).getTime(), now, true), "3 Oct");

console.log("== bodies");
expect("plain text is escaped, keeps lines", N.richBody("a < b & c\nnext"), "a &lt; b &amp; c<br>next");
expect("entities stay", N.richBody("Tom &amp; Jerry"), "Tom &amp; Jerry");
expect("allowed tags stay, bare", N.richBody('<b class="x">hi</b> <i>there</i>'), "<b>hi</b> <i>there</i>");
expect("links keep only href", N.richBody('<a href="https://x.org" onclick="evil()">x</a>'), '<a href="https://x.org">x</a>');
expect("other tags go", N.richBody("<span style='color:red'>red</span><script>x</script>"), "redx");
expect("empty", N.richBody(""), "");

console.log("== levels");
expect("percent", N.percent(50, 0, 200), 25);
expect("percent clamps", [N.percent(-5, 0, 100), N.percent(150, 0, 100)], [0, 100]);
expect("bad range", N.percent(5, 10, 10), 0);
expect("fill over 100 % stops at full", N.fill(130, 0, 100), 1);
expect("fill", N.fill(25, 0, 100), 0.25);
expect("volume icons", [N.volumeIcon(0, false), N.volumeIcon(20, false), N.volumeIcon(50, false), N.volumeIcon(90, false), N.volumeIcon(90, true)],
       ["volume_off", "volume_mute", "volume_down", "volume_up", "volume_off"]);
expect("power modes", [0, 1, 2, 9].map(N.profileLabel), ["Power saver", "Balanced", "Performance", "Balanced"]);
expect("workspace by number", N.workspaceLabel({ id: 3, idx: 3, name: "3" }), "Workspace 3");
expect("workspace with a name", N.workspaceLabel({ id: 9, idx: 2, name: "web" }), "Workspace 2: web");
expect("workspace, name only", N.workspaceLabel({ id: "x", name: "scratch" }), "scratch");
expect("no workspace", N.workspaceLabel(null), "");

console.log("== list model steps");
function apply(old, ops) {
  const cur = old.slice();
  for (const o of ops) {
    if (o.op === "remove") cur.splice(o.at, 1);
    else if (o.op === "move") cur.splice(o.to, 0, cur.splice(o.from, 1)[0]);
    else cur.splice(o.at, 0, o.key);
  }
  return cur;
}
const cases = [[[], ["a"]], [["a"], ["b", "a"]], [["a", "b", "c"], ["c", "a"]], [["a", "b"], ["b", "a"]], [["a", "b", "c"], ["d", "b", "e", "a"]], [["a"], []]];
for (const [o, n] of cases)
  expect(`${JSON.stringify(o)} -> ${JSON.stringify(n)}`, apply(o, N.plan(o, n)), n);
expect("a new one on top is one insert", N.plan(["a", "b"], ["c", "a", "b"]), [{ op: "insert", at: 0, key: "c" }]);
expect("nothing changed, nothing to do", N.plan(["a", "b"], ["a", "b"]), []);

console.log(`\n${count - fails}/${count} passed`);
process.exit(fails ? 1 : 0);
