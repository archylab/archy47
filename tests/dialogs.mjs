// The pure helpers of Archelon's dialogs (shell/src/Modules/ArchelonDialogs/dialogs.js),
// run in Node: the same file the shell loads, minus its `.pragma library` line.
// Run: node tests/dialogs.mjs (from the repo root)
import { readFileSync } from "node:fs";

const src = readFileSync("shell/src/Modules/ArchelonDialogs/dialogs.js", "utf8").replace(/^\.pragma library\n/, "");
const D = new Function(src + "\nreturn { keysOf, bindRows, memoryText, processRows, oneLine };")();

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}

console.log("== shortcuts");
expect("Super + Space", D.keysOf({ modmask: 64, key: "space" }), "Super + Space");
expect("Super + Shift + /", D.keysOf({ modmask: 65, key: "slash" }), "Super + Shift + /");
expect("Ctrl + Alt + letter", D.keysOf({ modmask: 12, key: "t" }), "Ctrl + Alt + T");
expect("media key", D.keysOf({ modmask: 0, key: "XF86AudioMute" }), "Mute");
expect("unknown XF86", D.keysOf({ modmask: 0, key: "XF86Calculator" }), "Calculator");   // gitleaks:allow (a key name, not a secret)
const binds = [
  { modmask: 64, key: "space", description: "Beacon" },
  { modmask: 64, key: "1", dispatcher: "workspace", arg: "1" },
  { modmask: 64, key: "V", description: "Clipboard history" },
  { modmask: 0, key: "Escape", submap: "resize", description: "Leave" }
];
expect("described only", D.bindRows(binds, "", false).map(r => r.title), ["Beacon", "Clipboard history"]);
expect("all: described first", D.bindRows(binds, "", true).map(r => r.title), ["Beacon", "Clipboard history", "workspace 1"]);
expect("search by words", D.bindRows(binds, "clip", true).map(r => r.keys), ["Super + V"]);
expect("search by keys", D.bindRows(binds, "super + 1", true).map(r => r.title), ["workspace 1"]);
expect("submaps left out", D.bindRows(binds, "leave", true).length, 0);

console.log("== processes");
const ps = [
  { pid: 10, command: "zsh", cpu: 0.1, memoryKB: 8000, username: "k" },
  { pid: 2, command: "firefox", cpu: 30, memoryKB: 1500000, username: "k", fullCommand: "/usr/lib/firefox/firefox" },
  { pid: 5, command: "cc1plus", cpu: 97, memoryKB: 600000, username: "k" },
  { pid: 1, command: "systemd", cpu: 0, memoryKB: 14000, username: "root" }
];
expect("by cpu", D.processRows(ps, "cpu", "", 0).map(p => p.pid), [5, 2, 10, 1]);
expect("by memory", D.processRows(ps, "memory", "", 0).map(p => p.pid), [2, 5, 1, 10]);
expect("by name", D.processRows(ps, "name", "", 0).map(p => p.command), ["cc1plus", "firefox", "systemd", "zsh"]);
expect("search command line", D.processRows(ps, "cpu", "lib/fire", 0).map(p => p.pid), [2]);
expect("search pid", D.processRows(ps, "cpu", "5", 0).map(p => p.pid), [5]);
expect("search user", D.processRows(ps, "cpu", "root", 0).map(p => p.pid), [1]);
expect("limit", D.processRows(ps, "cpu", "", 2).length, 2);
expect("input untouched", ps.map(p => p.pid), [10, 2, 5, 1]);
expect("KB", D.memoryText(900), "900 KB");
expect("MB", D.memoryText(600000), "586 MB");
expect("GB", D.memoryText(1500000), "1.4 GB");

console.log("== clipboard");
expect("one line", D.oneLine("a\n  b\tc ", 80), "a b c");
expect("cut", D.oneLine("abcdefghij", 5), "abcd…");

console.log(fails ? `\n${fails} of ${count} FAILED` : `\nall ${count} passed`);
process.exit(fails ? 1 : 0);
