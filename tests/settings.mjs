// Archelon Settings' thinking (shell/src/Modules/ArchelonSettings/settings.js) and its
// schema, run in Node: the same files the shell loads, minus their `.pragma library` line.
// Run: node tests/settings.mjs (from the repo root)
import { readFileSync, existsSync } from "node:fs";

const load = (f, names) => new Function(readFileSync(f, "utf8").replace(/^\.pragma library\n/, "") + `\nreturn { ${names} };`)();
const S = load("shell/src/Modules/ArchelonSettings/settings.js",
  "kindOf, keyOf, parseKey, shown, cards, choiceLabel, formatValue, sliderValue, stepChoice, searchIndex, search, check, rowsOf, pageTitle, resolve, OLD_PAGES, sliderT, sliderStep, sliderOff, sliderOnValue");

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}

const sample = [
  { id: "notifications", title: "Notifications", icon: "notifications", blurb: "Pop-ups, do not disturb",
    rows: [
      { toggle: "session:doNotDisturb", label: "Do not disturb", keywords: ["dnd", "quiet"] },
      { group: "Pop-ups" },
      { choice: "notificationPopupPosition", label: "Position", options: [[0, "Top right"], [2, "Top left"], [5, "Bottom centre"]] },
      { slider: "notificationTimeoutNormal", label: "Stay for", min: 1000, max: 30000, step: 500, unit: "ms" },
      { toggle: "notificationHistoryEnabled", label: "Keep a history" },
      { slider: "notificationHistoryMax", label: "History length", min: 10, max: 200, when: "notificationHistoryEnabled" },
      { page: "advanced", label: "Advanced" }
    ],
    pages: { advanced: { title: "Advanced", rows: [
      { group: "Hidden" },
      { toggle: "notificationsHideOnLock", label: "Hide on the lock screen", when: "!session:doNotDisturb" }
    ] } } },
  { id: "sound", title: "Sound", icon: "volume_up", blurb: "Speakers and microphones",
    rows: [ { custom: "AudioDevices", kind: "output", label: "Output" }, { action: "Test sound", call: "testSound" } ] }
];
const values = { "session:doNotDisturb": false, notificationPopupPosition: 2, notificationTimeoutNormal: 5000,
                 notificationHistoryEnabled: false, notificationHistoryMax: 50, notificationsHideOnLock: true };
const get = k => values[k];

console.log("== rows");
expect("kind of a row", sample[0].rows.map(S.kindOf), ["toggle", "group", "choice", "slider", "toggle", "slider", "page"]);
expect("keys: SettingsData, SessionData, a bar, a command",
       ["fontScale", "session:doNotDisturb", "bar:spacing", "cmd:firewall"].map(S.parseKey),
       [{ store: "settings", name: "fontScale" }, { store: "session", name: "doNotDisturb" },
        { store: "bar", name: "spacing" }, { store: "cmd", name: "firewall" }]);
expect("when: key", S.shown({ when: "a" }, k => ({ a: 1 })[k]), true);
expect("when: !key", S.shown({ when: "!a" }, k => ({ a: 1 })[k]), false);
expect("when: key=value", S.shown({ when: "pos=2" }, k => ({ pos: 2 })[k]), true);
expect("when: key!=value", S.shown({ when: "pos!=2" }, k => ({ pos: 2 })[k]), false);
expect("when, with a store prefix", S.shown({ when: "!session:doNotDisturb" }, get), true);

console.log("== cards");
const c = S.cards(sample[0], "", get);
expect("rows before the first group: a card without a heading", [c[0].title, c[0].rows.map(r => r.row.label)], ["", ["Do not disturb"]]);
expect("a group starts a card; hidden rows are left out",
       [c[1].title, c[1].rows.map(r => r.row.label)], ["Pop-ups", ["Position", "Stay for", "Keep a history", "Advanced"]]);
expect("...shown once their condition holds",
       S.cards(sample[0], "", k => k === "notificationHistoryEnabled" ? true : get(k))[1].rows.length, 5);
expect("each row carries its value and schema index", [c[1].rows[0].value, c[1].rows[0].index], [2, 2]);
expect("a sub-page", S.cards(sample[0], "advanced", get).map(x => x.title), ["Hidden"]);
expect("a card left empty isn't drawn", S.cards(sample[0], "advanced", k => k === "session:doNotDisturb" ? true : get(k)).length, 0);
expect("page title", S.pageTitle(sample[0], "advanced"), "Advanced");

console.log("== values");
const pos = sample[0].rows[2], stay = sample[0].rows[3];
expect("a choice's label", S.choiceLabel(pos, 2), "Top left");
expect("choice ← →", [S.stepChoice(pos, 2, 1), S.stepChoice(pos, 2, -1), S.stepChoice(pos, 5, 1)], [5, 0, 5]);
expect("slider: value from a position, on its step", [S.sliderValue(stay, 0), S.sliderValue(stay, 0.5), S.sliderValue(stay, 1), S.sliderValue(stay, 2)],
       [1000, 15500, 30000, 30000]);
expect("slider: shown with its unit", [S.formatValue(stay, 5000), S.formatValue({ unit: "%" }, 40), S.formatValue({ step: 0.05 }, 0.8)],
       ["5000 ms", "40%", "0.80"]);
expect("a 0..1 value in % reads as a percentage", S.formatValue({ unit: "%", min: 0.3, max: 1, step: 0.05 }, 0.85), "85%");

const size = { slider: "fontScale", label: "Text size", min: 75, max: 150, step: 5, unit: "%", scale: 100 };
expect("scale: 0.9 stored reads 90%", S.formatValue(size, 0.9), "90%");
expect("scale: the handle sits by what's shown", S.sliderT(size, 1.125), 0.5);
expect("scale: dragging stores the stored form (112.5 rounds to the 115 step)", S.sliderValue(size, 0.5), 1.15);
expect("scale: a step is a shown step", [S.sliderStep(size, 1, 1), S.sliderStep(size, 1.5, 1)], [1.05, 1.5]);
const gap = { slider: "hyprlandGapsOut", label: "Gaps", min: 0, max: 40, offValue: -1, fallback: 8, unit: "px" };
expect("offValue: reads Auto, handle at the start", [S.sliderOff(gap, -1), S.formatValue(gap, -1), S.sliderT(gap, -1)], [true, "Auto", 0]);
expect("offValue: turning it on writes the fallback", S.sliderOnValue(gap), 8);
expect("offValue: a step from off starts at the fallback", S.sliderStep(gap, -1, 1), 9);
expect("offLabel", S.formatValue(Object.assign({ offLabel: "Theme" }, gap), -1), "Theme");

console.log("== search");
const idx = S.searchIndex(sample);
const top = q => S.search(idx, q).map(e => e.label);
expect("by label: both history rows, the one starting with it first", top("history").slice(0, 2), ["History length", "Keep a history"]);
expect("by keyword: dnd", top("dnd")[0], "Do not disturb");
expect("word starts: 'do dist'", top("do dist")[0], "Do not disturb");
expect("a section by its name, first", top("sound")[0], "Sound");
expect("Advanced rows are found, with where they are",
       S.search(idx, "lock screen").map(e => [e.label, e.sectionTitle, e.pageTitle])[0],
       ["Hide on the lock screen", "Notifications", "Advanced"]);
expect("nothing typed: nothing", S.search(idx, "  "), []);
expect("a choice's options are found: 'bottom' finds Position", top("bottom")[0], "Position");
expect("no match", S.search(idx, "zzzz"), []);

console.log("== opening a page by name");
expect("a section", S.resolve(sample, "sound"), { section: "sound", page: "" });
expect("a section's page", S.resolve(sample, "notifications/advanced"), { section: "notifications", page: "advanced" });
expect("a page that isn't there: the section", S.resolve(sample, "notifications/nope"), { section: "notifications", page: "" });
expect("an old page name", S.resolve(sample, "notification_rules"), { section: "notifications", page: "" });
expect("unknown: the first section", S.resolve(sample, "zzz"), { section: "notifications", page: "" });

console.log("== checking a schema");
expect("the sample is fine", S.check(sample), []);
expect("problems are named", S.check([{ id: "x", title: "X", rows: [
  { toggle: "a", label: "A" }, { toggle: "a", label: "Again" }, { page: "nope", label: "N" }, { label: "nothing" },
  { action: "Do", hint: "" }, { slider: "s", label: "S" } ] }]),
  ["x[1]: a is also at x[0]", "x[2]: no page nope", "x[3]: needs exactly one kind (none)", "x[4]: action without run or call", "x[5]: slider without min and max"]);

const schemaFile = "shell/src/Modules/ArchelonSettings/schema.js";
if (existsSync(schemaFile)) {
  console.log("== the real schema");
  const { SECTIONS } = load(schemaFile, "SECTIONS");
  expect("it checks out", S.check(SECTIONS), []);
  const ids = SECTIONS.map(s => s.id);
  expect("the sections, in order", ids, ["network", "bluetooth", "sound", "displays", "appearance", "desktop", "notifications",
                                         "input", "beacon", "power", "lock", "security", "apps", "system"]);
  expect("every old page lands in a section", Object.entries(S.OLD_PAGES).filter(([, v]) => !ids.includes(v)), []);
  expect("every custom component exists",
         SECTIONS.flatMap(s => [s.rows || [], ...Object.values(s.pages || {}).map(p => p.rows || [])].flat())
           .filter(r => r.custom).map(r => r.custom).filter((n, i, a) => a.indexOf(n) === i)
           .filter(n => !existsSync(`shell/src/Modules/ArchelonSettings/Custom/${n}.qml`)), []);
}

console.log();
if (fails) { console.log(`${fails} of ${count} failed`); process.exit(1); }
console.log(`all ${count} passed`);
