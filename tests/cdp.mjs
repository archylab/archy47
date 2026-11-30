// Drives a page in an already running Chrome over the DevTools protocol, for
// tests/archpilot-web.py. Usage: node cdp.mjs <devtools port> <shot dir> '<steps json>'
// Steps: {go: url} {wait: text} {has: text} {click: text} {key: "k", ctrl} {type: text} {shot: name}
// Prints one JSON line per step: {i, ok, error?}.
import { writeFileSync } from "node:fs";

const [port, shots, stepsJson] = process.argv.slice(2);
const steps = JSON.parse(stepsJson);
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const page = targets.find(t => t.type === "page");
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
let id = 0;
const waiting = new Map();
ws.onmessage = m => {
  const msg = JSON.parse(m.data);
  if (msg.id && waiting.has(msg.id)) { waiting.get(msg.id)(msg); waiting.delete(msg.id); }
};
const send = (method, params = {}) => new Promise(res => { const n = ++id; waiting.set(n, res); ws.send(JSON.stringify({ id: n, method, params })); });
const evaluate = async expr => (await send("Runtime.evaluate", { expression: expr, returnByValue: true, awaitPromise: true })).result?.result?.value;
const html = () => evaluate("document.body.innerHTML");
const sleep = ms => new Promise(r => setTimeout(r, ms));
await send("Page.enable");
await send("Emulation.setDeviceMetricsOverride", { width: 1280, height: 860, deviceScaleFactor: 1, mobile: false });

for (const [i, s] of steps.entries()) {
  let ok = true, error;
  try {
    if (s.go) { await send("Page.navigate", { url: s.go }); await sleep(800); }
    else if (s.wait) {
      ok = false;
      for (let t = 0; t < 60 && !ok; t++) { ok = ((await html()) || "").includes(s.wait); if (!ok) await sleep(150); }
      if (!ok) error = `never showed ${JSON.stringify(s.wait)}`;
    } else if (s.has) {
      ok = ((await html()) || "").includes(s.has);
      if (!ok) error = `missing ${JSON.stringify(s.has)}`;
    } else if (s.click) {
      ok = await evaluate(`(() => {
        const want = ${JSON.stringify(s.click)};
        const els = [...document.querySelectorAll("button,[role=button],a,[role=menuitem],[cmdk-item]")];
        const el = els.find(e => e.textContent.trim() === want) || els.find(e => e.textContent.includes(want));
        if (!el) return false;
        el.click();
        return true;
      })()`);
      if (!ok) error = `nothing to click called ${JSON.stringify(s.click)}`;
      await sleep(400);
    } else if (s.key) {
      const mod = s.ctrl ? 2 : 0;
      const code = s.key.length === 1 ? "Key" + s.key.toUpperCase() : s.key;
      for (const type of ["keyDown", "keyUp"])
        await send("Input.dispatchKeyEvent", { type, key: s.key, code, modifiers: mod, windowsVirtualKeyCode: s.key === "Escape" ? 27 : s.key.toUpperCase().charCodeAt(0) });
      await sleep(350);
    } else if (s.type) {
      await evaluate(`document.querySelector("textarea")?.focus()`);
      await send("Input.insertText", { text: s.type });
      await sleep(300);
    } else if (s.shot) {
      await sleep(250);
      const r = await send("Page.captureScreenshot", { format: "png" });
      writeFileSync(`${shots}/${s.shot}.png`, Buffer.from(r.result.data, "base64"));
    }
  } catch (e) { ok = false; error = String(e); }
  console.log(JSON.stringify({ i, ok, error }));
}
ws.close();
process.exit(0);
