// Plugin contributions in the shell (shell/src/Services/plugins.js), run in Node: the same
// file the shell loads, minus its `.pragma library` line. With Settings' own checks on the
// pages it makes (settings.js) and the bar's (bar.js).
// Run: node tests/plugins.mjs (from the repo root)
import { readFileSync } from "node:fs";

const load = (f, names) => new Function(readFileSync(f, "utf8").replace(/^\.pragma library\n/, "") + `\nreturn { ${names} };`)();
const P = load("shell/src/Services/plugins.js",
  "isKey, parseKey, widgetsAt, defOf, face, rowsShown, strip, tiles, catalogEntry, prefixed, resultRows, settingKey, pageId, settingValue, pageRows, withPluginPages, contributions");
const S = load("shell/src/Modules/ArchelonSettings/settings.js", "check, cards, resolve, searchIndex, search, rowsOf, pageTitle");
const B = load("shell/src/Modules/ArchelonBar/bar.js", "entries, supported, widgetFile");

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}

const timer = { key: "plugin:focus:timer", plugin: "focus", pluginName: "Focus timer", id: "timer",
                where: ["bar", "control-center", "desktop"], title: "Focus", icon: "timer" };
const lockOnly = { key: "plugin:mail:unread", plugin: "mail", pluginName: "Mail", id: "unread", where: ["lock"], title: "Unread", icon: "mail" };
const defs = [timer, lockOnly];

console.log("== widget ids");
expect("a plugin widget id", P.parseKey("plugin:focus:timer"), { plugin: "focus", id: "timer" });
expect("not one: a built-in", P.isKey("clock"), false);
expect("not one: a bad plugin id", P.isKey("plugin:Focus:timer"), false);
expect("the bar draws plugin widgets", B.supported("plugin:focus:timer"), true);
expect("...from one file", B.widgetFile("plugin:focus:timer"), "Widgets/Plugin.qml");
expect("...and still skips unknown ids", B.supported("plugin:"), false);
expect("bar entries keep plugin widgets in place",
  B.entries(["clock", "plugin:focus:timer", { id: "plugin:focus:timer", enabled: false }, "nope"], "right").map(e => e.key),
  ["clock#1", "plugin:focus:timer#1"]);

console.log("== what a widget shows");
expect("where: the bar", P.widgetsAt(defs, "bar").map(d => d.key), ["plugin:focus:timer"]);
expect("where: the lock screen", P.widgetsAt(defs, "lock").map(d => d.key), ["plugin:mail:unread"]);
expect("before any update: its title and icon", P.face(timer, null),
  { title: "Focus", icon: "timer", text: "", tooltip: "", value: -1, on: false, urgent: false, hidden: false, steps: [], rows: [], mark: "", error: "", mono: false });
const f = P.face(timer, { text: "12:34", value: 1.7, on: true, icon: "hourglass_top" });
expect("its update's text and icon win", [f.text, f.icon], ["12:34", "hourglass_top"]);
expect("a level is kept to 0..1", f.value, 1);
expect("figures in the mono font", f.mono, true);
expect("words not", P.face(timer, { text: "Focus 3" }).mono, false);
expect("an error is carried", P.face(timer, {}, "boom").error, "boom");

console.log("== steps and rows");
const piped = P.face(timer, { text: "Failed: deploy", steps: ["ok", "busy", "bad", "idle", "later"], rows: [
  { text: "linux", detail: "tests 2/4", state: "busy", open: "https://example.com/1", steps: ["ok", "busy", "nope"] },
  { text: "iso", state: "ok" }, { text: "site", state: "bad", icon: "public" }, { text: "docs" }, { detail: "no text" }, "nope"] });
expect("steps: each a state, anything else idle", piped.steps, ["ok", "busy", "bad", "idle", "idle"]);
expect("no steps: none", P.face(timer, { steps: "ok" }).steps, []);
expect("a row: its state's icon, turning while busy, a link to open", piped.rows[0],
  { text: "linux", detail: "tests 2/4", state: "busy", icon: "progress_activity", busy: true, open: true, steps: ["ok", "busy", "idle"] });
expect("...no link, no detail", piped.rows[1], { text: "iso", detail: "", state: "ok", icon: "check_circle", busy: false, open: false, steps: [] });
expect("a mark is carried", P.face(timer, { mark: "github" }).mark, "github");
expect("...its own icon wins", [piped.rows[2].icon, piped.rows[2].state], ["public", "bad"]);
expect("...no state: no icon", [piped.rows[3].icon, piped.rows[3].state], ["", ""]);
expect("rows without a text are left out", piped.rows.length, 4);
expect("all the rows, when they fit", P.rowsShown(3, 85, 26), 3);
expect("not all: one line less, for “+2 more”", P.rowsShown(5, 110, 26), 3);
expect("fewer than two would show: none (the text instead)", [P.rowsShown(3, 59, 26), P.rowsShown(3, 25, 26)], [0, 0]);
expect("the strip: its steps", P.strip(piped, false), piped.steps);
const repos = P.face(timer, { rows: [{ text: "a", state: "ok" }, { text: "b", state: "bad" }, { text: "c" }] });
expect("...no steps and rows not drawn: their states", P.strip(repos, false), ["ok", "bad", "idle"]);
expect("...rows drawn: none", P.strip(repos, true), []);
expect("...one row: none", P.strip(P.face(timer, { rows: [{ text: "a", state: "ok" }] }), false), []);

console.log("== control centre tiles");
expect("a tile per control-centre widget", P.tiles(defs, { "plugin:focus:timer": { text: "4:00", on: true } }),
  [{ id: "plugin:focus:timer", title: "Focus", icon: "timer", on: true, sub: "4:00", busy: false, plugin: "focus" }]);
expect("off, with no text", P.tiles(defs, {})[0].sub, "Off");
expect("hidden ones aren't tiles", P.tiles(defs, { "plugin:focus:timer": { hidden: true } }), []);
expect("the bar's picker entry", P.catalogEntry(timer),
  { id: "plugin:focus:timer", text: "Focus", icon: "timer", description: "From the Focus timer plugin", plugin: "focus" });

console.log("== Beacon results");
const providers = [
  { key: "plugin:focus:length", plugin: "focus", pluginName: "Focus timer", name: "Focus timer", icon: "timer", prefix: "focus" },
  { key: "plugin:gh:repos", plugin: "gh", pluginName: "GitHub", name: "Repositories", icon: "code", prefix: "" }
];
const results = {
  "plugin:focus:length": { query: "focus 10", results: [{ title: "Focus for 10 minutes", action: "start_for", args: ["10"] }] },
  "plugin:gh:repos": { query: "focus 10", results: [{ title: "focus-app", subtitle: "a repo", copy: "https://x" }] }
};
const rows = P.resultRows(providers, results, "focus 10 ");
expect("typed its prefix: on top, under its name", rows.first.map(r => r.title), ["Focus timer", "Focus for 10 minutes"]);
expect("...and it runs its action", [rows.first[1].kind, rows.first[1].plugin, rows.first[1].action, rows.first[1].args, rows.first[1].hint],
  ["pluginResult", "focus", "start_for", ["10"], "↵ run"]);
expect("others after the usual results", rows.rest.map(r => r.title), ["Repositories", "focus-app"]);
expect("a copy result says so", rows.rest[1].hint, "↵ copy");
expect("answers for older text are left out", P.resultRows(providers, results, "focus 1"), { first: [], rest: [] });
expect("prefix: only the word and a space", [P.prefixed(providers[0], "focus 10"), P.prefixed(providers[0], "focused"), P.prefixed(providers[1], "x y")], [true, false, false]);

console.log("== a plugin's Settings page");
const focus = {
  id: "focus", name: "Focus timer", enabled: true,
  settings: {
    minutes: { type: "int", default: 25, min: 1, max: 180, label: "Focus minutes" },
    indicator: { type: "bool", default: true, label: "Indicator" },
    sound: { type: "choice", default: "bell", choices: ["bell", "none"] },
    note: { type: "string", default: "" }
  },
  settingsPage: [
    { group: "Sessions" },
    { slider: "minutes", min: 5, max: 120, step: 5, unit: "min" },
    { toggle: "indicator", label: "On-screen indicator", hint: "When a session starts" },
    { choice: "sound", labels: ["A bell", "Silent"], when: "indicator" },
    { text: "note", placeholder: "Say something", when: "sound!=none" },
    { action: "Start a session now", run: ["archelon-plugin", "run", "focus", "start"], icon: "play_arrow" },
    { info: "Add the widget to the bar." }
  ]
};
const page = P.pageRows(focus);
expect("rows bound to its settings", page.map(r => r.slider || r.toggle || r.choice || r.text || r.group || r.action || r.info),
  ["Sessions", "plugin:focus:minutes", "plugin:focus:indicator", "plugin:focus:sound", "plugin:focus:note", "Start a session now", "Add the widget to the bar."]);
expect("a slider: the row's range and unit, the setting's label", [page[1].label, page[1].min, page[1].max, page[1].step, page[1].unit],
  ["Focus minutes", 5, 120, 5, "min"]);
expect("a choice's labels", page[3].options, [["bell", "A bell"], ["none", "Silent"]]);
expect("a label from the name when it has none", page[4].label, "note");
expect("when names its own settings", [page[3].when, page[4].when], ["plugin:focus:indicator", "plugin:focus:sound!=none"]);
const sections = [{ id: "beacon", title: "Beacon & Plugins", icon: "search", rows: [{ group: "x" }, { info: "y" }],
                    pages: { advanced: { title: "Advanced", rows: [] } } }];
const index = { plugins: [focus, { id: "off", name: "Off", enabled: false, settingsPage: [{ info: "x" }] }] };
const withPages = P.withPluginPages(sections, index);
expect("its page joins Beacon & Plugins", Object.keys(withPages[0].pages), ["advanced", "plugin-focus"]);
expect("...titled with its name", S.pageTitle(withPages[0], "plugin-focus"), "Focus timer");
expect("...and passes Settings' own check", S.check(withPages), []);
expect("the schema itself isn't changed", Object.keys(sections[0].pages), ["advanced"]);
expect("\"plugin:focus\" opens it", S.resolve(withPages, "plugin:focus"), { section: "beacon", page: "plugin-focus" });
expect("a plugin without a page: the plugins list", S.resolve(withPages, "plugin:off"), { section: "beacon", page: "" });
expect("the section's old id still opens it", S.resolve(withPages, "spotlight/advanced"), { section: "beacon", page: "advanced" });
const state = { settings: { focus: { minutes: 40 } } };
const get = k => { const m = /^plugin:([^:]+):(.+)$/.exec(k); return m ? P.settingValue(state, focus, m[2]) : undefined; };
expect("values: yours, else the default", [get("plugin:focus:minutes"), get("plugin:focus:indicator")], [40, true]);
const cards = S.cards(withPages[0], "plugin-focus", get);
expect("it draws as cards, with its values", cards[0].rows.slice(0, 2).map(r => [r.kind, r.value]), [["slider", 40], ["toggle", true]]);
expect("Settings search finds its rows", S.search(S.searchIndex(withPages), "focus minutes", 3).map(e => [e.page, e.label])[0],
  ["plugin-focus", "Focus minutes"]);
expect("what PluginList says it adds",
  P.contributions({ widgets: [timer], providers: [providers[0]] }),
  ["Widget “Focus” for the bar, the control centre, the desktop", "Beacon results when you type “focus …”"]);

console.log();
if (fails) { console.log(`${fails} of ${count} failed`); process.exit(1); }
console.log(`all ${count} passed`);
