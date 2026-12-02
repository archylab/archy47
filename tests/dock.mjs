// Archelon Dock's thinking (shell/src/Modules/ArchelonDock/dock.js), run in Node: the same
// file the shell loads, minus its `.pragma library` line.
// Run: node tests/dock.mjs (from the repo root)
import { readFileSync } from "node:fs";

const src = readFileSync("shell/src/Modules/ArchelonDock/dock.js", "utf8").replace(/^\.pragma library\n/, "");
const names = [...src.matchAll(/^(?:var|function)\s+(\w+)/gm)].map(m => m[1]);
const D = new Function(src + `\nreturn { ${names.join(", ")} };`)();

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log(`  ok    ${label}`);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}
const ids = row => row.map(i => (i.first ? "|" : "") + i.id + (i.windows.length ? ":" + i.windows.length : "") + (i.focused ? "*" : ""));

console.log("== what a new dock starts with");
const has = list => id => list.includes(id);
expect("a browser, the terminal, the file manager", D.starters(has(["firefox", "com.mitchellh.ghostty", "com.system76.CosmicFiles", "google-chrome"])),
  ["google-chrome", "com.mitchellh.ghostty", "com.system76.CosmicFiles"]);
expect("only what's installed", D.starters(has(["kitty"])), ["kitty"]);
expect("nothing saved yet: the starters", D.pins(undefined, has(["kitty"])), ["kitty"]);
expect("everything unpinned stays that way", D.pins([], has(["kitty"])), []);
expect("saved pins as they are", D.pins(["a", "", "b"], has([])), ["a", "b"]);

console.log("== the row");
const wins = [{ app: "org.gnome.Calculator" }, { app: "com.mitchellh.ghostty" }, { app: "firefox", focused: true }, { app: "com.mitchellh.ghostty" }];
expect("pins first, then other open apps after a divider", ids(D.items(["firefox", "com.mitchellh.ghostty", "code"], wins)),
  ["firefox:1*", "com.mitchellh.ghostty:2", "code", "|org.gnome.Calculator:1"]);
expect("a window's id matches its pin whatever the case", ids(D.items(["Firefox.desktop"], [{ app: "firefox" }])), ["Firefox.desktop:1"]);
expect("no pins: just what's open, no divider", ids(D.items([], wins)), ["org.gnome.Calculator:1", "com.mitchellh.ghostty:2", "firefox:1*"]);
expect("nothing open: just the pins", ids(D.items(["a", "b", "a"], [])), ["a", "b"]);
expect("windows with no app id are left out", ids(D.items(["a"], [{ app: "" }, null])), ["a"]);

console.log("== a click");
const row = D.items(["firefox", "com.mitchellh.ghostty", "code"], wins);
expect("not open: start it", D.click(row[2], wins), { launch: true });
expect("open, not in front: its first window", D.click(row[1], wins), { focus: 1 });
expect("in front, one window: that window", D.click(row[0], wins), { focus: 2 });
const two = [{ app: "t", focused: true }, { app: "t" }, { app: "t" }];
expect("in front, more windows: the next", D.click(D.items([], two)[0], two), { focus: 1 });
const last = [{ app: "t" }, { app: "t" }, { app: "t", focused: true }];
expect("  and round to the first", D.click(D.items([], last)[0], last), { focus: 0 });

console.log("== minimised windows (the Classic desktop)");
const mins = [{ app: "t", minimized: true }, { app: "t", minimized: true }, { app: "u", minimized: true }, { app: "u" }];
const mrow = D.items([], mins);
expect("counted per app", mrow.map(i => i.minimized), [2, 1]);
expect("all minimised: bring the last one back", D.click(mrow[0], mins), { restore: 1 });
expect("some shown: focus a shown one, never a minimised one", D.click(mrow[1], mins), { focus: 3 });
const cyc = [{ app: "t", focused: true }, { app: "t", minimized: true }, { app: "t" }];
expect("  cycling skips the minimised", D.click(D.items([], cyc)[0], cyc), { focus: 2 });
expect("its menu offers them back", D.menu(mrow[0]).map(r => r.action + ": " + r.label),
  ["new: New window", "restore: Show all 2 minimised", "pin: Keep in Dock", "close: Close all 2 windows"]);
expect("  one of them", D.menu(mrow[1])[1].label, "Show minimised window");
expect("nothing minimised: no such row", D.menu(row[1]).some(r => r.action === "restore"), false);
expect("on the Classic desktop: always up", D.revealed({ classic: true }), true);

console.log("== the menu, pins");
expect("pinned, not open", D.menu(row[2]).map(r => r.action + ": " + r.label), ["new: Open", "unpin: Remove from Dock"]);
expect("open, not pinned", D.menu(row[3]).map(r => r.action + ": " + r.label), ["new: New window", "pin: Keep in Dock", "close: Close"]);
expect("several windows", D.menu(row[1]).map(r => r.label)[2], "Close all 2 windows");
expect("keep in the dock: at the end", D.pin(["a"], "b"), ["a", "b"]);
expect("  once", D.pin(["a", "B"], "b.desktop"), ["a", "B"]);
expect("remove", D.unpin(["a", "B", "c"], "b"), ["a", "c"]);

console.log("== when it shows");
expect("on the desktop: always", D.revealed({ onDesktop: true }), true);
expect("on a workspace: hidden", D.revealed({ onDesktop: false }), false);
expect("  until the pointer is at the edge or on it", D.revealed({ hovered: true }), true);
expect("  and while its menu is open", D.revealed({ menuOpen: true }), true);

console.log("== names and sizes");
expect("a name from an id", [D.tidyName("com.mitchellh.ghostty"), D.tidyName("google-chrome.desktop"), D.tidyName("")], ["Ghostty", "Google Chrome", ""]);
const m = D.metrics();
expect("the panel fits its icons", [D.panelWidth(m, 3, false), D.panelWidth(m, 4, true), D.panelHeight(m)], [172, 241, 64]);
expect("a menu of four rows fits above it", D.headroom(m) >= m.lift + 4 * m.row + 2 * m.pad, true);
expect("Classic keeps the panel and its margin clear", D.reserved(m), D.panelHeight(m) + m.margin);

console.log();
if (fails) { console.log(`${fails} of ${count} failed`); process.exit(1); }
console.log(`all ${count} passed`);
