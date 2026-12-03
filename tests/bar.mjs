// Archelon Bar's thinking (shell/src/Modules/ArchelonBar/bar.js), run in Node: the same file
// the shell loads, minus its `.pragma library` line. With the shared layout
// (Common/LayoutResolver.js) it also checks which bars land on which screen, and where.
// Run: node tests/bar.mjs (from the repo root)
import { readFileSync, existsSync } from "node:fs";
import { dirname, join } from "node:path";

const load = (f, names) => new Function(readFileSync(f, "utf8").replace(/^\.pragma library\n/, "") + `\nreturn { ${names} };`)();
// A JS library with its own `.import`s (SettingsSpec.js), everything it defines returned.
function loadAll(f) {
  let src = readFileSync(f, "utf8").replace(/^\.pragma library\n/, "");
  const deps = {};
  src = src.replace(/^\.import "([^"]+)" as (\w+)\s*$/gm, (_, path, name) => {
    deps[name] = loadAll(join(dirname(f), path));
    return "";
  });
  const names = [...src.matchAll(/^(?:var|function|const|let)\s+(\w+)/gm)].map(m => m[1]);
  return new Function(...Object.keys(deps), src + `\nreturn { ${names.join(", ")} };`)(...Object.values(deps));
}
const dir = "shell/src/Modules/ArchelonBar";
const B = load(`${dir}/bar.js`, "WIDGETS, supported, widgetFile, entries, isBar, position, edge, metrics, thickness, layoutConfig, revealed, windowTitle, rate, wheelStep, level, networkIcon, workspaceLabel");
const R = load("shell/src/Common/LayoutResolver.js", "resolveScreen, coversScreen");
const Spec = loadAll("shell/src/Common/settings/SettingsSpec.js");

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}

const defaults = Spec.SPEC.barConfigs.def[0];

console.log("== widgets");
expect("every widget has its file", Object.keys(B.WIDGETS).filter(id => !existsSync(`${dir}/${B.widgetFile(id)}`)), []);
const defaultIds = ["leftWidgets", "centerWidgets", "rightWidgets"].flatMap(k => defaults[k]);
expect("the default lists are all drawn", defaultIds.filter(id => !B.supported(id)), []);
expect("the spec's extra ids are drawn",
       ["network", "vpn", "bluetooth", "volume", "idleInhibitor", "keyboard_layout_name", "privacyIndicator", "powerMenuButton",
        "systemUpdate", "notepadButton", "colorPicker", "spacer", "separator"].filter(id => !B.supported(id)), []);
expect("an unknown id has no file", B.widgetFile("island"), "");
expect("the defaults: numbered workspaces left, the Island in the middle, one row of icons on the right", [defaults.leftWidgets, defaults.centerWidgets], [["workspaceSwitcher"], ["desktopMode", "archelonIsland"]]);
expect("the defaults, as entries", B.entries(defaults.rightWidgets, "right").slice(0, 2).map(e => [e.id, e.key, e.section]),
       [["launcherButton", "launcherButton#1", "right"], ["systemTray", "systemTray#1", "right"]]);
expect("objects keep their options; hidden and unknown entries drop out quietly",
       B.entries(["clock", { id: "clock", clockCompactMode: true }, { id: "battery", enabled: false }, "runningApps", { id: "nope" }, null, 3], "center")
         .map(e => [e.key, e.options]),
       [["clock#1", { id: "clock" }], ["clock#2", { id: "clock", clockCompactMode: true }]]);
expect("an old entry naming its widget widgetId", B.entries([{ widgetId: "vpn" }]).map(e => e.id), ["vpn"]);
expect("no list, no widgets", B.entries(undefined), []);

console.log("== where and how big");
expect("top, bottom; left and right show on top", [0, 1, 2, 3, undefined].map(p => B.edge({ position: p })), ["top", "bottom", "top", "top", "top"]);
expect("island and dot configs aren't bars", [{}, { island: true }, { dot: true }, null].map(B.isBar), [true, false, false, false]);
expect("36 px, 13 px text, 17 px icons at font scale 1", [B.metrics(1).height, B.metrics(1).text, B.metrics(1).icon], [36, 13, 17]);
expect("icons in even 30 px slots, islands 28 px tall and centred", [B.metrics(1).slot, B.metrics(1).pill, B.metrics(1).inset], [30, 28, 4]);
expect("scaled with the bar's font scale", [B.metrics(1.25).height, B.metrics(1.25).text, B.metrics(1.25).icon], [45, 16, 21]);
expect("a missing or silly scale is 1; extremes are held", [B.metrics(undefined).height, B.metrics("x").height, B.metrics(9).height, B.metrics(0.1).height], [36, 36, 72, 18]);
expect("thickness on whole, even device pixels", [B.thickness(1, 1), B.thickness(1, 1.5), B.thickness(1.1, 1)], [36, 36, 40]);

console.log("== what the shared layout is told");
const lc = B.layoutConfig(Object.assign({}, defaults, { position: 3, spacing: 12, bottomGap: 6, gothCornersEnabled: true, hideOnLastDisplay: true, useOverlayLayer: true }));
expect("flush, no gaps or curves, on top, never overlay",
       [lc.position, lc.attachToScreenEdge, lc.spacing, lc.bottomGap, lc.gothCornersEnabled, lc.hideOnLastDisplay, lc.useOverlayLayer, lc.maximizeDetection],
       [0, true, 0, 0, false, false, false, false]);
expect("what the bar reads passes through", [lc.id, lc.autoHide, lc.transparency, lc.fontScale, lc.rightWidgets.length],
       [defaults.id, defaults.autoHide, defaults.transparency, defaults.fontScale, defaults.rightWidgets.length]);
const island = { id: "i", island: true, position: 2 };
expect("an island config is left alone", B.layoutConfig(island) === island, true);
const raw = { id: "x", position: 2 };
B.layoutConfig(raw);
expect("the config itself isn't changed", raw, { id: "x", position: 2 });

console.log("== which bars on which screen");
const screens = [{ name: "eDP-1", model: "A", x: 0, y: 0, width: 1920, height: 1200, scale: 1.25 },
                 { name: "DP-1", model: "B", x: 1920, y: 0, width: 2560, height: 1440, scale: 1 }];
function layout(configs, screen, list = screens) {
  const inputs = configs.map(c => {
    const config = B.layoutConfig(c);
    return { config, flattened: false, barThickness: B.thickness(c.fontScale, screen.scale), wingSize: 0,
             popupThickness: B.thickness(c.fontScale, screen.scale) };
  });
  const l = R.resolveScreen(inputs, screen, { screens: list, displayNameMode: "system", framePreferences: [],
                                              effectiveFrameEnabled: false, effectiveConnected: false, frameThickness: 16, frameBarSize: 40 });
  return l.instances.map(i => [i.barId, i.edge, i.kind, i.exclusiveZone]);
}
const bar = (o) => Object.assign({}, defaults, o);
expect("the default bar: every screen, on top, reserving its thickness",
       screens.map(s => layout([defaults], s)), [[["default", "top", "bar", 36.8]], [["default", "top", "bar", 36]]]);
expect("a bar for one display only", screens.map(s => layout([bar({ screenPreferences: ["DP-1"] })], s).length), [0, 1]);
expect("...and on the only display left when that one is unplugged",
       layout([bar({ screenPreferences: ["DP-1"], showOnLastDisplay: true })], screens[0], [screens[0]]).length, 1);
expect("...but not when showOnLastDisplay is off",
       layout([bar({ screenPreferences: ["DP-1"], showOnLastDisplay: false })], screens[0], [screens[0]]).length, 0);
expect("hideOnLastDisplay is ignored", layout([bar({ hideOnLastDisplay: true })], screens[0], [screens[0]]).length, 1);
expect("a disabled bar isn't anywhere", layout([bar({ enabled: false })], screens[1]), []);
expect("a Left bar sits on top", layout([bar({ position: 2 })], screens[1]), [["default", "top", "bar", 36]]);
expect("auto-hide and hidden bars reserve nothing", [layout([bar({ autoHide: true })], screens[1]), layout([bar({ visible: false })], screens[1])],
       [[["default", "top", "bar", -1]], [["default", "top", "bar", -1]]]);
expect("a top and a bottom bar, each reserving its own edge",
       layout([defaults, bar({ id: "b", position: 1, fontScale: 1.25 })], screens[1]), [["default", "top", "bar", 36], ["b", "bottom", "bar", 46]]);
expect("two on top stack (placed by margins, not exclusive zones)",
       layout([defaults, bar({ id: "b", position: 3 })], screens[1]).map(i => [i[0], i[1], i[3]]), [["default", "top", -1], ["b", "top", -1]]);
expect("the Island's own config gets no bar row", layout([{ id: "i", island: true, enabled: true, position: 0 }], screens[1]).filter(i => i[2] === "bar"), []);

console.log("== showing and hiding");
const st = (o) => B.revealed(Object.assign({ visible: true, autoHide: false }, o));
expect("shown, unless hidden", [st({}), st({ visible: false }), st({ visible: undefined })], [true, false, true]);
expect("auto-hide: out while hovered, a popout is open, or IPC asked",
       [st({ autoHide: true }), st({ autoHide: true, hovered: true }), st({ autoHide: true, popoutOpen: true }), st({ autoHide: true, ipcReveal: true })],
       [false, true, true, true]);
expect("hidden beats everything", st({ visible: false, autoHide: true, hovered: true }), false);

console.log("== the widgets' small rules");
expect("titles lose the app's name",
       [B.windowTitle("notes.md - Zed", "Zed"), B.windowTitle("Inbox — Mozilla Firefox", "Mozilla Firefox"), B.windowTitle("Zed", "Zed"),
        B.windowTitle("", "Zed"), B.windowTitle("", "Zed", true), B.windowTitle("plain", ""), B.windowTitle("Files", "Files", true)],
       ["notes.md", "Inbox", "Zed", "", "Zed", "plain", "Files"]);
expect("rates", [0, 512, 1300, 35000, 5.6 * 1024 * 1024, 3 * 1024 ** 3].map(B.rate), ["0 B", "512 B", "1.3 K", "34 K", "5.6 M", "3.0 G"]);
expect("the wheel: 5 % a notch, touchpads summed", [B.wheelStep(120, 0), B.wheelStep(-240, 0), B.wheelStep(40, 0), B.wheelStep(40, 90)],
       [[5, 0], [-5, 0], [0, 40], [1, 0]]);
expect("levels", [B.level(50, 60, 80), B.level(70, 60, 80), B.level(90, 60, 80), B.level(NaN, 60, 80)], ["", "warn", "danger", ""]);
expect("network icons",
       [{ toggling: true }, { status: "ethernet" }, { status: "wifi", wifiIcon: "wifi_2_bar" }, { status: "vpn", ethernet: true },
        { status: "vpn", wifiIcon: "wifi" }, { status: "disconnected" }].map(B.networkIcon),
       ["sync", "lan", "wifi_2_bar", "lan", "wifi", "wifi_off"]);
const ws = { id: 7, name: "7" };
expect("workspace labels",
       [B.workspaceLabel(ws, {}), B.workspaceLabel(ws, { showIndex: true }), B.workspaceLabel({ id: 3, name: "web" }, { showName: true }),
        B.workspaceLabel({ id: 3, name: "web" }, { showName: true, showIndex: true }), B.workspaceLabel(ws, { superNumbers: true, ids: [2, 7, 4] }),
        B.workspaceLabel(null, {})],
       ["", "7", "web", "3: web", "3", ""]);

console.log();
if (fails) { console.log(`${fails} of ${count} failed`); process.exit(1); }
console.log(`all ${count} passed`);
