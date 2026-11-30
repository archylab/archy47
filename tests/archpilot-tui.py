#!/usr/bin/env python3
"""archpilot's terminal app, end to end: a real archpilot server in a throwaway home,
a stand-in assistant that edits a config file and answers like Claude Code, and the app
driven through Textual's test pilot: start page, F1, /commands, suggestions, a turn
with its own diff and undo, the new-output hint, finding, new and deleting chats.
Needs python-textual (archpilot's own dependency). Run: tests/archpilot-tui.py"""
import asyncio, json, os, socket, subprocess, sys, tempfile, time, urllib.request

REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "archpilot")
S = tempfile.mkdtemp(prefix="archpilot-tui-")
with socket.socket() as s:   # a free port, never the real archpilot's
    s.bind(("127.0.0.1", 0))
    PORT = s.getsockname()[1]
FAKE = """#!/usr/bin/env python3
# Stands in for Claude Code: edits a config file and answers in stream-json.
import json, os, sys, time
prompt = sys.argv[sys.argv.index("-p") + 1] if "-p" in sys.argv else ""
p = os.path.expanduser("~/.config/test/app.conf")
out = lambda o: (print(json.dumps(o)), sys.stdout.flush())
out({"type": "system", "subtype": "init", "session_id": "fake-session"})
time.sleep(0.5)
out({"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Read", "input": {"file_path": p}}]}})
out({"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Edit", "input": {"file_path": p}}]}})
open(p, "w").write("gaps = 4\\n")
time.sleep(0.5)
reply = "Made the gaps smaller: **8 → 4** in `~/.config/test/app.conf`."
if "long" in prompt:
    time.sleep(2)
    reply = "\\n\\n".join(f"Line {i} of a long answer." for i in range(1, 121))
out({"type": "assistant", "message": {"content": [{"type": "text", "text": reply}]}})
out({"type": "result", "subtype": "success", "result": reply})
"""
os.makedirs(f"{S}/home/.config/test")
os.makedirs(f"{S}/home/.config/archpilot")
os.makedirs(f"{S}/shots")
open(f"{S}/home/.config/test/app.conf", "w").write("gaps = 8\n")
open(f"{S}/fake-claude", "w").write(FAKE)
os.chmod(f"{S}/fake-claude", 0o755)
open(f"{S}/home/.config/archpilot/config.json", "w").write(json.dumps(
    {"port": PORT, "access": "system", "agents": {"claude": {"bin": f"{S}/fake-claude"}}}))
ENV = dict(os.environ, HOME=f"{S}/home", XDG_CONFIG_HOME=f"{S}/home/.config",
           XDG_STATE_HOME=f"{S}/home/.local/state", XDG_CACHE_HOME=f"{S}/home/.cache",
           XDG_DATA_HOME=f"{S}/home/.local/share")
os.environ.update(ENV)
sys.path.insert(0, REPO)
results = []


def check(name, ok, detail=""):
    results.append((name, bool(ok), detail))
    print(("  ok    " if ok else "  FAIL  ") + name + (f"   [{detail}]" if detail and not ok else ""))


def api(path, body=None):
    req = urllib.request.Request(f"http://127.0.0.1:{PORT}{path}",
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.loads(r.read())


server = subprocess.Popen([sys.executable, f"{REPO}/archpilot.py", "serve"], env=ENV,
                          stdout=open(f"{S}/server.log", "w"), stderr=subprocess.STDOUT)
for _ in range(100):
    try:
        urllib.request.urlopen(f"http://127.0.0.1:{PORT}/ping", timeout=1)
        break
    except Exception:
        time.sleep(0.1)

import tui  # noqa: E402  (after HOME points at the throwaway home)


async def main():
    app = tui.Archpilot(PORT)
    conf = f"{S}/home/.config/test/app.conf"
    async with app.run_test(size=(150, 46)) as pilot:
        shot = lambda name: app.save_screenshot(f"{name}.svg", f"{S}/shots")
        await pilot.pause(1.5)
        shot("1-start")
        welcome = app.query(tui.Welcome)
        check("start page shows the welcome and suggestions", welcome and len(app.query(tui.Suggestion)) >= 3,
              f"{len(app.query(tui.Suggestion))} suggestions")

        await pilot.press("f1"); await pilot.pause(0.3)
        check("F1 opens every key on one page", isinstance(app.screen, tui.Help))
        shot("2-help")
        await pilot.press("escape"); await pilot.pause(0.3)
        check("Escape closes it", not isinstance(app.screen, tui.Help))

        prompt = app.query_one("#prompt")
        prompt.focus()
        await pilot.press("slash"); await pilot.pause(0.3)
        hints = str(app.query_one("#hints").render())
        shot("3-slash")
        check("typing / lists the commands", "/new" in hints or "new" in hints, hints[:120])
        for k in "help":
            await pilot.press(k)
        await pilot.press("enter"); await pilot.pause(0.3)
        check("/help opens the key page", isinstance(app.screen, tui.Help))
        await pilot.press("escape"); await pilot.pause(0.2)
        check("/help clears the prompt", app.query_one("#prompt").text == "")

        for k in "/nosuchthing":
            await pilot.press(k if k != "/" else "slash")
        await pilot.press("enter"); await pilot.pause(0.3)
        check("an unknown /command is refused, not sent", app.query_one("#prompt").text == "/nosuchthing"
              and not app.api.get("/api/state").get("conversations"))
        app.query_one("#prompt").clear()

        await pilot.press("alt+1"); await pilot.pause(0.3)
        first = app.query_one("#prompt").text
        check("Alt+1 puts the first suggestion in the prompt", first.strip() != "", repr(first))
        app.query_one("#prompt").clear()

        for k in "make the gaps smaller":
            await pilot.press("space" if k == " " else k)
        await pilot.press("enter")
        for _ in range(60):
            await pilot.pause(0.5)
            c = app.conv
            if c and c["messages"] and c["messages"][-1].get("status") in ("done", "failed"):
                break
        await pilot.pause(1.5)
        shot("4-turn")
        last = app.conv["messages"][-1] if app.conv else {}
        check("a message runs a turn to the end", last.get("status") == "done", last.get("status") or last.get("error"))
        check("the assistant changed the file", open(conf).read() == "gaps = 4\n")
        check("the turn shows its card", len(app.query(tui.Turn)) == 1)
        tid = last.get("turn")
        check("no 'new output' hint when everything is on screen", "new output" not in str(app.query_one("#status").render()),
              str(app.query_one("#status").render()))

        app.action_turn_diff(tid); await pilot.pause(2)
        check("the turn's 'view diff' shows the change", isinstance(app.screen, tui.DiffView))
        shot("5-diff")
        diff_text = " ".join(str(w.render()) for w in app.screen.query("Static"))
        check("the diff names the file and both values", "app.conf" in diff_text and "8" in diff_text and "4" in diff_text)
        await pilot.press("escape"); await pilot.pause(0.3)

        app.action_turn_undo(tid); await pilot.pause(0.5)
        check("the turn's 'undo' asks first", isinstance(app.screen, tui.Confirm))
        shot("6-undo-confirm")
        await pilot.press("y")
        for _ in range(30):
            await pilot.pause(0.5)
            if open(conf).read() == "gaps = 8\n":
                break
        check("undo puts the file back", open(conf).read() == "gaps = 8\n", open(conf).read().strip())
        await pilot.pause(1)
        shot("7-after-undo")

        app.query_one("#prompt").focus()
        for k in "a long answer please":
            await pilot.press("space" if k == " " else k)
        await pilot.press("enter"); await pilot.pause(1)
        await pilot.press("pageup"); await pilot.press("pageup"); await pilot.pause(0.3)
        for _ in range(40):
            await pilot.pause(0.5)
            if app.conv["messages"][-1].get("status") == "done":
                break
        await pilot.pause(1)
        check("the hint shows when new output is out of view", "new output" in str(app.query_one("#status").render()),
              str(app.query_one("#status").render()))
        shot("7b-long")
        await pilot.press("end"); await pilot.pause(0.5)
        check("End jumps there and the hint goes", "new output" not in str(app.query_one("#status").render()))
        await pilot.press("ctrl+f"); await pilot.pause(0.3)
        check("Ctrl+F jumps to the chat filter", getattr(app.focused, "id", "") == "filter")
        for k in "zzz":
            await pilot.press(k)
        await pilot.pause(0.3)
        shot("8-find")
        await pilot.press("escape"); await pilot.pause(0.3)

        app.query_one("#prompt").focus()
        for k in "/new":
            await pilot.press(k if k != "/" else "slash")
        await pilot.press("enter"); await pilot.pause(1)
        check("/new starts a new chat", not (app.conv and app.conv.get("messages")))
        await pilot.press("alt+up"); await pilot.pause(1)
        check("Alt+Up goes back to the earlier chat", bool(app.conv and app.conv.get("messages")))
        check("the chat is listed before /delete", len(app.api.get("/api/state").get("conversations") or []) >= 1)
        app.query_one("#prompt").focus()
        for k in "/delete":
            await pilot.press(k if k != "/" else "slash")
        await pilot.press("enter"); await pilot.pause(0.5)
        check("/delete asks first", isinstance(app.screen, tui.Confirm))
        await pilot.press("y"); await pilot.pause(1.5)
        check("/delete removes the chat", not app.api.get("/api/state").get("conversations"), str(app.api.get("/api/state").get("conversations")))
        shot("9-end")


try:
    asyncio.run(main())
finally:
    server.terminate()
    server.wait(timeout=10)
    import shutil
    shutil.rmtree(S, ignore_errors=True)
fails = [r for r in results if not r[1]]
print(f"\n{len(results) - len(fails)} of {len(results)} passed")
sys.exit(1 if fails else 0)
