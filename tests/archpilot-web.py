#!/usr/bin/env python3
"""archpilot's web app, end to end: a real archpilot server in a throwaway home, a
stand-in assistant that edits a config file, and the built React app (archpilot/ui)
rendered by headless Chrome: the start page, a finished turn with its change card, and
the server's guards (token cookie, asset names, CSP). The render checks drive Chrome or
Chromium over DevTools (tests/cdp.mjs, with Node); without them only the server checks run. Run: tests/archpilot-web.py"""
import http.cookiejar, json, os, shutil, socket, subprocess, sys, tempfile, time, urllib.error, urllib.request

REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "archpilot")
S = tempfile.mkdtemp(prefix="archpilot-web-")
with socket.socket() as s:
    s.bind(("127.0.0.1", 0))
    PORT = s.getsockname()[1]
BASE = f"http://127.0.0.1:{PORT}"
FAKE = """#!/usr/bin/env python3
import json, os, sys, time
p = os.path.expanduser("~/.config/test/app.conf")
out = lambda o: (print(json.dumps(o)), sys.stdout.flush())
out({"type": "system", "subtype": "init", "session_id": "fake-session"})
out({"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Read", "input": {"file_path": p}}]}})
out({"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Bash", "input": {"command": "cat " + p}}]}})
open(p, "w").write("gaps = 4\\n")
time.sleep(0.3)
reply = "Made the gaps smaller: **8 → 4** in `~/.config/test/app.conf`.\\n\\n```bash\\npkexec pacman -S foo\\n```"
out({"type": "assistant", "message": {"content": [{"type": "text", "text": reply}]}})
out({"type": "result", "subtype": "success", "result": reply})
"""
home = f"{S}/home"
# The sandbox needs unprivileged user namespaces; CI runners may not allow them.
ACCESS = "sandbox" if shutil.which("bwrap") and subprocess.run(
    ["bwrap", "--ro-bind", "/", "/", "true"], capture_output=True).returncode == 0 else "system"
os.makedirs(f"{home}/.config/test")
os.makedirs(f"{home}/.config/archpilot")
os.makedirs(f"{S}/shots")
open(f"{home}/.config/test/app.conf", "w").write("gaps = 8\n")
os.makedirs(f"{home}/.local/bin")
FAKE_BIN = f"{home}/.local/bin/fake-claude"   # inside home: the sandbox hides /tmp
open(FAKE_BIN, "w").write(FAKE)
os.chmod(FAKE_BIN, 0o755)
open(f"{home}/.config/archpilot/config.json", "w").write(json.dumps(
    {"port": PORT, "access": ACCESS, "agents": {"claude": {"bin": FAKE_BIN}}}))
ENV = dict(os.environ, HOME=home, XDG_CONFIG_HOME=f"{home}/.config", XDG_STATE_HOME=f"{home}/.local/state",
           XDG_CACHE_HOME=f"{home}/.cache", XDG_DATA_HOME=f"{home}/.local/share")
ENV.pop("HYPRLAND_INSTANCE_SIGNATURE", None)  # never touch the real desktop
results = []


def check(name, ok, detail=""):
    results.append((name, bool(ok)))
    print(("  ok    " if ok else "  FAIL  ") + name + (f"   [{detail}]" if detail and not ok else ""))


jar = http.cookiejar.CookieJar()
web = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))


def get(path, opener=web):
    try:
        with opener.open(BASE + path, timeout=10) as r:
            return r.status, dict(r.headers), r.read()
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers), e.read()


def post(path, body):
    req = urllib.request.Request(BASE + path, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json", "X-Archpilot": "1"})
    with web.open(req, timeout=10) as r:
        return json.loads(r.read())


server = subprocess.Popen([sys.executable, f"{REPO}/archpilot.py", "serve"], env=ENV,
                          stdout=open(f"{S}/server.log", "w"), stderr=subprocess.STDOUT)
try:
    for _ in range(100):
        try:
            urllib.request.urlopen(BASE + "/ping", timeout=1)
            break
        except Exception:
            time.sleep(0.1)
    token = open(f"{home}/.local/state/archpilot/token").read().strip()

    # ---- server guards
    code, _, _ = get("/", urllib.request.build_opener())
    check("the page needs the token cookie", code == 403, code)
    code, h, page = get(f"/?t={token}")
    page = page.decode()
    check("the token URL sets the cookie and serves the app", code == 200 and '<div id="root">' in page, code)
    check("the first state is embedded (no loading flash)", "window.BOOT = " in page and '"agents"' in page)
    csp = h.get("Content-Security-Policy", "")
    check("the page has a strict CSP", "default-src 'self'" in csp and "frame-ancestors 'none'" in csp, csp)
    js = page.split('src="/assets/')[1].split('"')[0]
    code, h, body = get("/assets/" + js)
    check("the bundle is served, cached immutably", code == 200 and "immutable" in h.get("Cache-Control", "")
          and h.get("Content-Type", "").startswith("text/javascript") and len(body) > 10000, code)
    code, _, _ = get("/assets/../archpilot.py")
    code2, _, _ = get("/assets/%2e%2e%2farchpilot.py")
    check("asset names can't leave ui/assets", code == 404 and code2 == 404, (code, code2))
    code, _, _ = get("/assets/" + js, urllib.request.build_opener())
    check("assets need the cookie too", code == 403, code)

    # ---- a turn, through the API the app uses
    conv = post("/api/new", {"agent": "claude"})
    turn = post("/api/send", {"conv": conv["id"], "text": "make the gaps smaller"})["turn"]
    for _ in range(100):
        c = json.loads(get(f"/api/conv/{conv['id']}")[2])
        t = next(m for m in c["messages"] if m.get("turn") == turn)
        if t["status"] not in ("queued", "running"):
            break
        time.sleep(0.2)
    check("the turn finishes and records its change", t["status"] == "done"
          and [ch["path"] for ch in t["changes"]] == [".config/test/app.conf"], t.get("error") or t["status"])

    # ---- the React app in headless Chrome, driven over DevTools
    chrome = next((shutil.which(b) for b in ("google-chrome-stable", "google-chrome", "chromium") if shutil.which(b)), None)
    if not (chrome and shutil.which("node")):
        print("  skip  render checks: needs Chrome or Chromium, and Node")
    else:
        prof = f"{S}/chrome"
        browser = subprocess.Popen([chrome, "--headless=new", "--disable-gpu", "--no-first-run", "--no-default-browser-check",
                                    f"--user-data-dir={prof}", "--window-size=1280,860", "--remote-debugging-port=0",
                                    "about:blank"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=ENV)
        try:
            for _ in range(100):
                if os.path.exists(f"{prof}/DevToolsActivePort"):
                    break
                time.sleep(0.1)
            dport = open(f"{prof}/DevToolsActivePort").read().split()[0]
            steps = [
                {"go": f"{BASE}/?t={token}"}, {"wait": "What should we change?"}, {"shot": "1-home"},
                {"has": "make the gaps smaller"},
                {"click": "make the gaps smaller"}, {"wait": "Made the gaps smaller"}, {"shot": "2-turn"},
                {"has": "<strong>8 → 4</strong>"}, {"has": "2 steps"}, {"has": "Changed 1 file"}, {"has": "Needs root"},
                {"click": "View changes"}, {"wait": "What this turn changed"}, {"has": "gaps = 4"}, {"shot": "3-diff"},
                {"key": "Escape"}, {"key": "k", "ctrl": True}, {"wait": "Type a command"}, {"shot": "4-palette"},
                {"key": "Escape"}, {"type": "/"}, {"wait": "/undo"}, {"shot": "5-slash"},
            ]
            r = subprocess.run(["node", os.path.join(os.path.dirname(os.path.abspath(__file__)), "cdp.mjs"),
                                dport, f"{S}/shots", json.dumps(steps)], capture_output=True, text=True, timeout=120)
            out = {x["i"]: x for x in map(json.loads, filter(None, r.stdout.splitlines()))}
            names = {
                1: "the start page renders", 3: "the chat list shows the chat", 5: "opening the chat renders the reply",
                7: "the reply renders as markdown", 8: "steps are summarised", 9: "the turn has a change card",
                10: "root commands are flagged", 12: "View changes opens the diff", 13: "the diff shows the new line",
                17: "Ctrl+K opens the command palette", 21: "typing / lists the commands",
            }
            for i, n in names.items():
                x = out.get(i, {})
                check(n, x.get("ok"), x.get("error") or (r.stderr[-300:] if not out else "no result"))
            print(f"  screenshots in {S}/shots")
        finally:
            browser.terminate()
            browser.wait(5)

    # ---- undo, as the card's button does
    r = post("/api/undo", {"turn": turn})
    check("undo puts the file back", r["reverted"] == [".config/test/app.conf"]
          and open(f"{home}/.config/test/app.conf").read() == "gaps = 8\n", r)
finally:
    server.terminate()
    server.wait(5)

failed = [n for n, ok in results if not ok]
print(f"\n{len(results) - len(failed)}/{len(results)} passed" + (f"; server log {S}/server.log" if failed else ""))
sys.exit(1 if failed else 0)
