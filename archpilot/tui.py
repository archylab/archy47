"""archpilot in the terminal: the chat as a keyboard-first TUI (Textual).

`archpilot tui` runs it; `archpilot` opens it in its own Ghostty window (app_id
"archy47.archpilot"). It is only a front end: the archpilot server (archpilot.py serve) runs
the assistants, snapshots every turn and does undo, exactly as for the web window.
Colours come from the desktop theme (DankMaterialShell, set by archy47-theme) and follow it
live.

Performance notes
  * The UI thread never waits on the network. Two background threads long-poll the server
    (/api/conv/<id>?rev=N&wait=S and /api/state?v=N&wait=S), so an update shows the moment
    it happens and an idle app does no work at all.
  * Rendering is incremental: each message keeps its widget, and a streaming turn only
    touches its newest block. Finished text is rendered once (Rich Markdown, cached).
  * The only timer is the spinner, and it runs only while a turn is working.
"""
import json
import os
import time
import urllib.error
import urllib.request
from functools import lru_cache
from pathlib import Path

from rich.box import ROUNDED
from rich.console import Group
from rich.markdown import Heading, Markdown as RichMarkdown
from rich.panel import Panel
from rich.text import Text
from rich.theme import Theme as RichTheme
from textual import on, work
from textual.app import App, ComposeResult, SystemCommand
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.markup import escape
from textual.screen import ModalScreen
from textual.theme import Theme
from textual.widgets import Footer, Label, ListItem, ListView, OptionList, Static, TextArea
from textual.widgets.option_list import Option
from textual.worker import get_current_worker

STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "archpilot"
SPIN = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
LONG_POLL = 25          # seconds the server may hold a request
STEPS_SHOWN = 3         # activity lines shown per group unless expanded


# ------------------------------------------------------------------ server client

class Api:
    def __init__(self, port):
        self.base = f"http://127.0.0.1:{port}"
        self.token = (STATE_DIR / "token").read_text().strip()

    def _req(self, method, path, body=None, timeout=10):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(self.base + path, data=data, method=method, headers={
            "Cookie": f"archpilot={self.token}", "X-Archpilot": "1",
            "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            try:
                return {"error": json.loads(e.read()).get("error", str(e))}
            except ValueError:
                return {"error": str(e)}
        except (OSError, ValueError) as e:
            return {"error": f"archpilot server unreachable ({e.__class__.__name__})", "offline": True}

    def get(self, path, timeout=10):
        return self._req("GET", path, timeout=timeout)

    def post(self, path, body):
        return self._req("POST", path, body)


# ------------------------------------------------------------------ theme

def extra_vars(colors):
    """archpilot's own colour names, on top of Textual's theme variables."""
    g = (colors or {}).get
    return {
        "muted": g("on_surface_variant", "#d7c1c2"),
        "line": g("outline_variant", "#524343"),
        "faint": g("outline", "#9f8c8c"),
        "raised": g("surface_container_high", "#322828"),
        "sunken": g("surface_container_low", "#22191a"),
    }


def theme_from(colors, mode="dark"):
    g = (colors or {}).get
    return Theme(
        name="archy47",
        primary=g("primary", "#ffb3b6"),
        secondary=g("secondary", "#e6bdbe"),
        accent=g("tertiary", "#e6c08d"),
        error=g("error", "#ffb4ab"),
        warning=g("tertiary", "#e6c08d"),
        success="#9bd4a0" if mode != "light" else "#2e7d32",
        foreground=g("on_surface", "#f0dede"),
        background=g("surface_container_lowest", "#140c0c"),
        surface=g("surface", "#1a1111"),
        panel=g("surface_container", "#271d1e"),
        dark=mode != "light",
        variables={**extra_vars(colors), "footer-key-foreground": g("primary", "#ffb3b6"),
                   "input-selection-background": f"{g('primary', '#ffb3b6')} 35%"},
    )


def markdown_styles(colors):
    """Styles for Rich Markdown (assistant text), so it matches the theme."""
    g = (colors or {}).get
    p, t, fg = g("primary", "#ffb3b6"), g("tertiary", "#e6c08d"), g("on_surface", "#f0dede")
    hi = g("surface_container_high", "#322828")
    return RichTheme({
        "markdown.h1": f"bold {p}", "markdown.h2": f"bold {p}", "markdown.h3": f"bold {fg}",
        "markdown.h4": f"bold {fg}", "markdown.h5": f"italic {fg}", "markdown.h6": f"italic {fg}",
        "markdown.code": f"{t} on {hi}", "markdown.code_block": f"on {hi}",
        "markdown.link": f"underline {p}", "markdown.link_url": f"underline {p}",
        "markdown.block_quote": f"italic {g('on_surface_variant', '#d7c1c2')}",
        "markdown.item.bullet": f"bold {p}", "markdown.item.number": f"bold {p}",
        "markdown.hr": g("outline_variant", "#524343"),
        "markdown.table.border": g("outline_variant", "#524343"),
    })


class LeftHeading(Heading):
    LEVEL_ALIGN = {}  # Rich centres h1/h2; in a chat every heading sits on the left.


class ChatMarkdown(RichMarkdown):
    elements = {**RichMarkdown.elements, "heading_open": LeftHeading}


@lru_cache(maxsize=512)
def md(text):
    return ChatMarkdown(text, code_theme="ansi_dark", hyperlinks=True)


# ------------------------------------------------------------------ formatting

def ago(ts):
    s = max(0, time.time() - (ts or 0))
    for n, u in ((86400, "d"), (3600, "h"), (60, "m")):
        if s >= n:
            return f"{int(s // n)}{u} ago"
    return "just now"


def clock(a, b=None):
    if not a:
        return ""
    s = int((b or time.time()) - a)
    return f"{s // 60}:{s % 60:02d}" if s >= 60 else f"{s}s"


def blocks_of(parts):
    """Parts -> display blocks: consecutive activity lines group together."""
    out = []
    for p in parts:
        if p["kind"] == "activity":
            if out and out[-1][0] == "steps":
                out[-1][1].append(p["text"])
            else:
                out.append(("steps", [p["text"]]))
        else:
            out.append(("text", p["text"]))
    return [(k, tuple(v) if k == "steps" else v) for k, v in out]


STATUS = {"done": ("$success", "●", "done"), "failed": ("$error", "●", "failed"),
          "stopped": ("$warning", "●", "stopped"), "queued": ("$faint", "○", "queued"),
          "running": ("$primary", None, "working")}


# ------------------------------------------------------------------ message widgets

def palette(colors, mode="dark"):
    """Hex colours for the parts drawn with Rich (turn bodies), from the theme."""
    g = (colors or {}).get
    return {"primary": g("primary", "#ffb3b6"), "accent": g("tertiary", "#e6c08d"),
            "error": g("error", "#ffb4ab"), "warning": g("tertiary", "#e6c08d"),
            "success": "#9bd4a0" if mode != "light" else "#2e7d32",
            "fg": g("on_surface", "#f0dede"), "muted": g("on_surface_variant", "#d7c1c2"),
            "faint": g("outline", "#9f8c8c"), "line": g("outline_variant", "#524343")}


def step_text(text, P):
    """One activity line, with a glyph for what kind of step it is."""
    t = Text(no_wrap=True, overflow="ellipsis")
    if text.startswith("$ "):
        t.append("❯ ", P["accent"])
        t.append(text[2:], P["fg"])
        return t
    head, _, rest = text.partition(" ")
    low = head.lower()
    glyph = ("✎" if low in ("edit", "write", "multiedit", "notebookedit", "update", "add", "delete")
             else "◌" if low in ("read", "ls", "view", "cat")
             else "⌕" if low in ("grep", "glob", "search", "find")
             else "⊕" if low.startswith("web") or low == "fetch"
             else "◆" if low in ("task", "agent", "todowrite")
             else "·")
    t.append(glyph + " ", P["faint"])
    t.append(head, P["muted"])
    if rest:
        t.append(" " + rest, P["fg"])
    return t


def steps_renderable(steps, expanded, P):
    lines = steps if expanded or len(steps) <= STEPS_SHOWN + 1 else steps[-STEPS_SHOWN:]
    hidden = len(steps) - len(lines)
    rows = []
    if hidden:
        r = Text("┊ ", P["line"])
        r.append(f"{hidden} earlier step{'s' if hidden != 1 else ''} · Ctrl+E shows all", P["faint"])
        rows.append(r)
    for i, s in enumerate(lines):
        r = Text("└ " if i == len(lines) - 1 else "├ ", P["line"], no_wrap=True, overflow="ellipsis")
        rows.append(r + step_text(s, P))
    return Group(*rows)


def tail_renderables(m, P):
    out = []
    if m.get("error"):
        out.append(Panel(Text(str(m["error"]).strip(), P["error"]), box=ROUNDED, border_style=P["error"],
                         title=Text(" error ", f"bold {P['error']}"), title_align="left", padding=(0, 1)))
    ch = m.get("changes") or []
    sysc = m.get("system") or {}
    checks = m.get("checks") or []
    undone = m.get("undone")
    if ch or sysc:
        files = [f"~/{c['path']}" for c in ch] + list(sysc.get("files") or [])
        rows = []
        for f in files[:8]:
            rows.append(Text.assemble(("✎ ", P["accent"]), (f, P["faint"] if undone else P["fg"])))
        if len(files) > 8:
            rows.append(Text(f"… {len(files) - 8} more", P["faint"]))
        for p in sysc.get("installed") or []:
            rows.append(Text.assemble(("+ ", P["success"]), (p, P["fg"]), (" package", P["faint"])))
        for p in sysc.get("removed") or []:
            rows.append(Text.assemble(("− ", P["error"]), (p, P["fg"]), (" package", P["faint"])))
        if checks:
            rows.append(Text(""))
        for c in checks:
            ok = c.get("ok")
            r = Text.assemble(("✓ " if ok else "✗ ", P["success"] if ok else P["error"]),
                              (c.get("name", ""), P["fg"]))
            if not ok and c.get("output"):
                r.append("\n  " + str(c["output"]).strip()[:300], P["faint"])
            rows.append(r)
        n = len(files)
        pk = len(sysc.get("installed") or []) + len(sysc.get("removed") or [])
        title = ", ".join(x for x in (f"changed {n} file{'s' if n != 1 else ''}" if n else "",
                                      f"{pk} package{'s' if pk != 1 else ''}" if pk else "") if x)
        colour = P["line"] if undone else P["accent"]
        out.append(Panel(Group(*rows), box=ROUNDED, border_style=colour, padding=(0, 1),
                         title=Text(f" {title} ", f"bold {P['faint'] if undone else P['accent']}"),
                         title_align="left",
                         subtitle=Text(" undone " if undone else " Ctrl+D diff · Ctrl+U undo ",
                                       P["warning"] if undone else P["faint"]),
                         subtitle_align="right"))
    elif checks:
        out.append(Group(*[Text.assemble(("✓ " if c.get("ok") else "✗ ", P["success"] if c.get("ok") else P["error"]),
                                         (c.get("name", ""), P["fg"])) for c in checks]))
    return out


class UserMsg(Static):
    def __init__(self, m):
        super().__init__(classes="user")
        self.border_title = "you"
        self.update(Text(m["text"]))


class SystemMsg(Static):
    def __init__(self, m):
        super().__init__(escape(m.get("text", "")), classes="sysmsg")


class Turn(Vertical):
    """One assistant turn: a one-line head (status, spinner) and one body widget that draws
    the steps, the text and the changes card. Few widgets keep relayout cheap; the body
    re-renders only when the turn's content changes."""

    def __init__(self, m, agent_label, expanded):
        super().__init__(classes="turn")
        self.m = m
        self.agent_label = agent_label
        self.expanded = expanded
        self.sig = None
        self.ready = False
        self.head = Static(classes="turn-head")
        self.body = Static(classes="turn-body")

    def compose(self) -> ComposeResult:
        yield self.head
        yield self.body

    def on_mount(self):
        self.ready = True
        self.apply(self.m, force=True)

    @property
    def running(self):
        return self.m.get("status") in ("running", "queued")

    def set_head(self, spin=""):
        m = self.m
        colour, icon, word = STATUS.get(m.get("status", ""), ("$primary", None, m.get("status", "")))
        icon = icon or spin or SPIN[0]
        t = f"[{colour}]{icon}[/] [b]{escape(self.agent_label)}[/]  [$faint]{word}"
        if m.get("started"):
            t += f" · {clock(m.get('started'), m.get('finished'))}"
        n = sum(1 for p in m.get("parts", []) if p["kind"] == "activity")
        if n:
            t += f" · {n} step{'s' if n != 1 else ''}"
        self.head.update(t + "[/]")

    def apply(self, m, force=False, expanded=None):
        self.m = m
        if expanded is not None:
            self.expanded = expanded
        if not self.ready:  # on_mount renders it
            return
        self.set_head()
        sig = (len(m.get("parts", [])), (m.get("parts") or [{}])[-1].get("text"), m.get("status"),
               m.get("error"), json.dumps(m.get("changes")), json.dumps(m.get("system")),
               json.dumps(m.get("checks")), m.get("undone"), self.expanded)
        if sig == self.sig and not force:
            return
        self.sig = sig
        P = self.app.pal
        parts = []
        blocks = blocks_of(m.get("parts", []))
        for kind, val in blocks:
            parts.append(steps_renderable(list(val), self.expanded, P) if kind == "steps" else md(val))
            parts.append(Text(""))
        if m.get("status") == "running" and not blocks:
            parts += [Text("thinking…", P["faint"]), Text("")]
        tail = tail_renderables(m, P)
        for t in tail:
            parts += [t, Text("")]
        while parts and isinstance(parts[-1], Text) and not parts[-1].plain:
            parts.pop()
        self.body.update(Group(*parts))
        self.body.display = bool(parts)


# ------------------------------------------------------------------ modals

class Picker(ModalScreen):
    """Pick one option; returns its id."""
    BINDINGS = [Binding("escape", "dismiss", "Close")]

    def __init__(self, title, options, current=None):
        super().__init__()
        self.title_text = title
        self.options = options
        self.current = current

    def compose(self) -> ComposeResult:
        with Vertical(classes="modal") as v:
            v.border_title = self.title_text
            v.border_subtitle = "↑↓ choose · Enter pick · Esc close"
            ol = OptionList(*[Option(label, id=oid) for oid, label in self.options])
            yield ol

    def on_mount(self):
        ol = self.query_one(OptionList)
        ids = [o for o, _ in self.options]
        if self.current in ids:
            ol.highlighted = ids.index(self.current)
        ol.focus()

    @on(OptionList.OptionSelected)
    def chosen(self, ev):
        self.dismiss(ev.option.id)


class Confirm(ModalScreen):
    BINDINGS = [Binding("y,enter", "yes", "Yes"), Binding("n,escape", "no", "No")]

    def __init__(self, title, question):
        super().__init__()
        self.title_text = title
        self.q = question

    def compose(self) -> ComposeResult:
        with Vertical(classes="modal") as v:
            v.border_title = self.title_text
            v.border_subtitle = "y / Enter yes · n / Esc no"
            yield Static(self.q, classes="modal-body")

    def action_yes(self):
        self.dismiss(True)

    def action_no(self):
        self.dismiss(False)


def colour_diff(diff):
    """A unified diff as Textual markup, in the theme's colours."""
    rows, adds, dels, files = [], 0, 0, 0
    for line in diff.splitlines():
        e = escape(line)
        if line.startswith("diff --git"):
            files += 1
            name = line.split(" b/", 1)[-1] if " b/" in line else line[11:]
            rows += ["", f"[b $primary]▍{escape(name)}[/]"]
        elif line.startswith(("index ", "--- ", "+++ ", "new file", "deleted file", "similarity")):
            continue
        elif line.startswith("@@"):
            rows.append(f"[$faint]{e}[/]")
        elif line.startswith("+"):
            adds += 1
            rows.append(f"[$success]{e}[/]")
        elif line.startswith("-"):
            dels += 1
            rows.append(f"[$error]{e}[/]")
        else:
            rows.append(f"[$muted]{e}[/]")
    return "\n".join(rows).strip("\n"), adds, dels, files


class DiffView(ModalScreen):
    BINDINGS = [Binding("escape,q,ctrl+d", "dismiss", "Close"),
                Binding("j,down", "scroll(1)", show=False), Binding("k,up", "scroll(-1)", show=False),
                Binding("space,pagedown", "page(1)", show=False), Binding("b,pageup", "page(-1)", show=False),
                Binding("g,home", "edge(0)", show=False), Binding("G,end", "edge(1)", show=False)]

    def __init__(self, diff):
        super().__init__()
        self.diff = diff or ""

    def compose(self) -> ComposeResult:
        body, adds, dels, files = colour_diff(self.diff)
        with Vertical(classes="modal wide") as v:
            v.border_title = (f"changes · {files} file{'s' if files != 1 else ''} · "
                              f"[$success]+{adds}[/] [$error]−{dels}[/]") if self.diff else "changes"
            v.border_subtitle = "j/k scroll · space page · q close"
            with VerticalScroll(id="diff"):
                yield Static(body or "[$faint](no differences)[/]")

    def on_mount(self):
        self.query_one("#diff").focus()

    def action_scroll(self, n):
        self.query_one("#diff").scroll_relative(y=n, animate=False)

    def action_page(self, n):
        s = self.query_one("#diff")
        s.scroll_relative(y=n * max(1, s.size.height - 2), animate=False)

    def action_edge(self, end):
        s = self.query_one("#diff")
        (s.scroll_end if end else s.scroll_home)(animate=False)


# ------------------------------------------------------------------ input

class Prompt(TextArea):
    """Enter sends; Alt+Enter or Ctrl+J adds a new line; Up on an empty prompt recalls."""
    BINDINGS = [Binding("ctrl+j,alt+enter,shift+enter", "newline", "New line", show=False)]

    def action_newline(self):
        self.insert("\n")

    async def _on_key(self, event):
        if event.key == "enter":
            event.prevent_default()
            event.stop()
            self.app.action_send()
            return
        if event.key == "up" and not self.text and self.app.last_sent:
            event.prevent_default()
            event.stop()
            self.load_text(self.app.last_sent)
            self.move_cursor(self.document.end)
            return
        await super()._on_key(event)


class ChatRow(ListItem):
    def __init__(self, cid, text):
        self.label = Static(text, classes="chat-row")
        super().__init__(self.label, name=cid)
        self.text = text

    def set(self, text):
        if text != self.text:
            self.text = text
            self.label.update(text)


# ------------------------------------------------------------------ app

class Archpilot(App):
    TITLE = "archpilot"
    CSS = """
    Screen { background: $background; layers: base overlay; }

    #top { height: 1; background: $panel; padding: 0 1; }
    #brand { width: auto; color: $primary; text-style: bold; padding: 0 1; }
    #chat-title { width: 1fr; color: $muted; padding: 0 1; text-overflow: ellipsis; }
    .pill { width: auto; padding: 0 1; margin-left: 1; }
    #agent-pill { background: $primary 18%; color: $primary; }
    #access-pill { background: $warning 18%; color: $warning; }
    #access-pill.sandbox { background: $success 18%; color: $success; }
    #conn-pill { background: $error 25%; color: $error; display: none; }
    #conn-pill.offline { display: block; }

    #side { width: 34; background: $surface; border-right: vkey $line; }
    #side.hidden { display: none; }
    #side-title { height: 1; padding: 0 2; margin: 1 0 0 0; color: $faint; text-style: bold; }
    #chats { background: $surface; height: 1fr; padding: 0 1; }
    #chats > ListItem { padding: 0 1; margin: 0 0 1 0; background: $surface; }
    #chats > ListItem.-highlight { background: $raised; }
    #chats:focus > ListItem.-highlight { background: $primary 22%; }
    #chats > ListItem.current { border-left: outer $primary; padding-left: 0; }
    #side-foot { height: auto; padding: 1 2; border-top: hkey $line; color: $muted; }

    #main { width: 1fr; }
    #log { height: 1fr; padding: 0 2; scrollbar-size-vertical: 1; scrollbar-color: $line;
           scrollbar-color-hover: $faint; scrollbar-color-active: $primary;
           scrollbar-background: $background; scrollbar-background-hover: $background;
           scrollbar-background-active: $background; align-horizontal: center; }
    #log > * { max-width: 112; }
    .empty { width: 100%; height: auto; margin: 3 2; }
    .user { height: auto; margin: 1 0 0 0; padding: 0 1; background: $panel; color: $foreground;
            border: round $primary 50%; border-title-color: $primary; border-title-style: bold; }
    .sysmsg { height: auto; margin: 1 0 0 0; padding: 0 1; color: $warning; border-left: outer $warning; }
    .turn { height: auto; margin: 1 0 0 0; padding: 0 0 0 1; }
    .turn-head { height: 1; color: $muted; }
    .turn-body { height: auto; padding: 0 0 0 2; }

    #status { height: 1; padding: 0 3; color: $faint; }
    #prompt { height: auto; min-height: 3; max-height: 12; margin: 0 1 0 1; padding: 0 1;
              border: round $line; background: $surface; border-title-color: $faint;
              border-subtitle-color: $faint; }
    #prompt:focus { border: round $primary; border-title-color: $primary; }
    #prompt .text-area--cursor-line { background: transparent; }

    .modal { width: 68; height: auto; max-height: 80%; padding: 1 2; background: $surface;
             border: round $primary; border-title-color: $primary; border-title-style: bold;
             border-subtitle-color: $faint; }
    .modal.wide { width: 92%; height: 88%; padding: 0 1; }
    .modal-body { height: auto; }
    #diff { height: 1fr; scrollbar-size-vertical: 1; scrollbar-color: $line; }
    Picker, Confirm, DiffView { align: center middle; background: $background 70%; }
    OptionList { background: $surface; border: none; height: auto; max-height: 16; padding: 0; }
    OptionList > .option-list--option-highlighted { background: $primary 22%; color: $foreground; }
    Footer { background: $panel; }
    Toast { background: $raised; border-left: outer $primary; }
    """
    BINDINGS = [
        Binding("ctrl+n", "new_chat", "New", priority=True),
        Binding("ctrl+o", "pick_agent", "Assistant", priority=True),
        Binding("ctrl+x", "stop", "Stop", priority=True),
        Binding("ctrl+d", "diff", "Diff", priority=True),
        Binding("ctrl+u", "undo", "Undo", priority=True),
        Binding("ctrl+s", "access", "Access", priority=True),
        Binding("ctrl+b", "toggle_side", "Chats", priority=True),
        Binding("ctrl+e", "expand", "Steps", show=False, priority=True),
        Binding("ctrl+l", "login", "Sign in", show=False, priority=True),
        Binding("ctrl+w", "delete_chat", "Delete chat", show=False, priority=True),
        Binding("alt+up", "chat_prev", "Previous chat", show=False, priority=True),
        Binding("alt+down", "chat_next", "Next chat", show=False, priority=True),
        Binding("pageup", "log_page(-1)", show=False, priority=True),
        Binding("pagedown", "log_page(1)", show=False, priority=True),
        Binding("end", "log_end", show=False),
        Binding("tab", "focus_next", "Chats ⇄ prompt", show=False),
        Binding("ctrl+q", "quit", "Quit", priority=True),
    ]

    def __init__(self, port, theme=None, theme_file=None):
        super().__init__()
        self.api = Api(port)
        self.theme_fn = theme
        self.theme_file = Path(theme_file) if theme_file else None
        self.theme_mtime = None
        t = theme() if theme else self.api.get("/api/theme")
        self.ap_colors = t.get("colors") or {}
        self.ap_mode = t.get("mode", "dark")
        self.theme_mtime = t.get("mtime")
        # First data before the first frame, so the app opens complete (no loading flash).
        # The event loop isn't running yet, so this blocks nothing.
        self.state = self.api.get("/api/state")
        if "error" in self.state:
            self.state = {}
        self.conv = None
        self.agent = "claude"
        convs = [c for c in self.state.get("conversations", []) if not c.get("deleted")]
        if convs:
            c = self.api.get(f"/api/conv/{convs[0]['id']}")
            if "error" not in c:
                self.conv = c
                self.agent = c.get("agent", self.agent)
        self.expanded = False
        self.views = []
        self.view_conv = None
        self.rows = {}
        self.last_sent = ""
        self.spinner = None
        self.tick = 0
        self.unread = False

    # ---- layout
    def compose(self) -> ComposeResult:
        with Horizontal(id="top"):
            yield Static("◆ archpilot", id="brand")
            yield Static("", id="chat-title")
            yield Static("offline", id="conn-pill", classes="pill")
            yield Static("", id="agent-pill", classes="pill")
            yield Static("", id="access-pill", classes="pill")
        with Horizontal():
            with Vertical(id="side"):
                yield Static("CHATS", id="side-title")
                yield ListView(id="chats")
                yield Static("", id="side-foot")
            with Vertical(id="main"):
                yield VerticalScroll(id="log")
                yield Static("", id="status")
                yield Prompt(id="prompt", placeholder="Ask archpilot to change your setup…")
        yield Footer(compact=True)

    def welcome(self):
        a = escape(self.label(self.agent))
        return (f"[b $primary]What should change?[/]\n"
                f"[$muted]Ask {a} in plain words. It edits your setup, then shows you what it changed.[/]\n\n"
                "[$faint]try[/]  [$foreground]make the window gaps smaller[/]\n"
                "     [$foreground]install VS Code and theme it to match[/]\n"
                "     [$foreground]turn on night light after sunset[/]\n\n"
                "[$faint]Every turn is snapshotted.[/] [b $primary]Ctrl+U[/] [$faint]undoes it,[/] "
                "[b $primary]Ctrl+D[/] [$faint]shows the diff.\n"
                "Anything that needs root asks for your password first.[/]")

    def get_css_variables(self):
        # The stylesheet is parsed before on_mount applies the theme, so supply the
        # custom names from the start.
        return {**super().get_css_variables(), **extra_vars(getattr(self, "ap_colors", None))}

    def apply_theme(self):
        self.pal = palette(self.ap_colors, self.ap_mode)
        self.register_theme(theme_from(self.ap_colors, self.ap_mode))
        self.console.push_theme(markdown_styles(self.ap_colors))
        md.cache_clear()
        if self.theme == "archy47":
            self.refresh_css()
        self.theme = "archy47"

    def on_mount(self):
        self.apply_theme()
        self.apply_state(self.state)
        self.render_conv(scroll_end=True)
        self.query_one("#prompt").focus()
        self.watch_state()
        if self.conv:
            self.watch_conv(self.conv["id"], self.conv.get("rev", -1))
        if self.theme_file:
            self.set_interval(2.0, self.check_theme)

    def get_system_commands(self, screen):
        yield from super().get_system_commands(screen)
        for title, help_, fn in (
                ("New chat", "Start a fresh conversation (Ctrl+N)", self.action_new_chat),
                ("Switch assistant", "Claude Code, Codex or Grok (Ctrl+O)", self.action_pick_agent),
                ("Show what changed", "Diff of the last turn that changed files (Ctrl+D)", self.action_diff),
                ("Undo last change", "Put files back as they were before the turn (Ctrl+U)", self.action_undo),
                ("Toggle access", "System access ⇄ home-only sandbox (Ctrl+S)", self.action_access),
                ("Show all steps", "Expand every step of every turn (Ctrl+E)", self.action_expand),
                ("Sign in", "Open a terminal to sign in to the assistant (Ctrl+L)", self.action_login),
                ("Delete chat", "Remove this chat from the list (Ctrl+W)", self.action_delete_chat),
                ("Toggle chat list", "Hide or show the sidebar (Ctrl+B)", self.action_toggle_side)):
            yield SystemCommand(title, help_, fn)

    # ---- background sync (long-poll; never on the UI thread)
    @work(thread=True, exclusive=True, group="state")
    def watch_state(self):
        worker = get_current_worker()
        v = self.state.get("version", -1)
        while not worker.is_cancelled:
            t0 = time.monotonic()
            st = self.api.get(f"/api/state?v={v}&wait={LONG_POLL}", timeout=LONG_POLL + 10)
            if worker.is_cancelled:
                return
            if "error" in st:
                self.call_from_thread(self.set_offline, True)
                time.sleep(1.5)
                continue
            self.call_from_thread(self.set_offline, False)
            nv = st.get("version", -1)
            self.call_from_thread(self.apply_state, st)
            # An older server ignores ?wait and answers at once: don't spin.
            if nv == v or nv == -1 or time.monotonic() - t0 < 0.05:
                time.sleep(1.0 if nv == -1 else 0.05)
            v = nv

    @work(thread=True, exclusive=True, group="conv")
    def watch_conv(self, cid, rev=-1):
        worker = get_current_worker()
        while not worker.is_cancelled:
            t0 = time.monotonic()
            c = self.api.get(f"/api/conv/{cid}?rev={rev}&wait={LONG_POLL}", timeout=LONG_POLL + 10)
            if worker.is_cancelled:
                return
            if "error" in c:
                time.sleep(1.5 if c.get("offline") else 5)
                continue
            if not c.get("unchanged"):
                rev = c.get("rev", 0)
                self.call_from_thread(self.apply_conv, c)
            elif time.monotonic() - t0 < 0.05:  # older server without long-poll
                time.sleep(0.4)

    def set_offline(self, off):
        self.query_one("#conn-pill").set_class(off, "offline")

    def check_theme(self):
        try:
            mt = self.theme_file.stat().st_mtime
        except OSError:
            return
        if mt != self.theme_mtime:
            self.theme_mtime = mt
            t = self.theme_fn()
            self.ap_colors, self.ap_mode = t.get("colors") or {}, t.get("mode", "dark")
            self.apply_theme()
            if self.conv:
                self.render_conv(scroll_end=False, rebuild=True)

    # ---- applying data
    def label(self, agent):
        return (self.state.get("agents", {}).get(agent) or {}).get("label", agent or "")

    def apply_state(self, st):
        self.state = st
        convs = [c for c in st.get("conversations", []) if not c.get("deleted")]
        lv = self.query_one("#chats", ListView)
        cur = self.conv["id"] if self.conv else None
        want = []
        for c in convs:
            busy = "[$primary]●[/] " if c.get("busy") else ""
            want.append((c["id"], f"{busy}[b]{escape(c.get('title') or 'New chat')}[/]\n"
                                  f"[$faint]{escape(self.label(c.get('agent')))} · {ago(c.get('updated'))}[/]"))
        ids = [cid for cid, _ in want]
        have = [item.name for item in lv.children if isinstance(item, ChatRow)]
        if ids == have:
            for item, (_, text) in zip(lv.children, want):
                item.set(text)
        else:
            keep = lv.index
            lv.clear()
            lv.extend(ChatRow(cid, text) for cid, text in want)
            if cur in ids:
                lv.index = ids.index(cur)
            elif keep is not None and ids:
                lv.index = min(keep, len(ids) - 1)
        for item in lv.children:
            item.set_class(item.name == cur, "current")
        self.query_one("#side-title", Static).update(f"CHATS [$line]{len(ids)}[/]" if ids else "CHATS")
        self.update_chrome()

    def update_chrome(self):
        st = self.state
        access = st.get("access", "system")
        sb = st.get("sandbox") or {}
        agent = self.conv["agent"] if self.conv else self.agent
        self.query_one("#agent-pill", Static).update(escape(self.label(agent)))
        ap = self.query_one("#access-pill", Static)
        ap.update("system access" if access == "system" else "sandbox · home only")
        ap.set_class(access != "system", "sandbox")
        title = (self.conv or {}).get("title") or "New chat"
        self.query_one("#chat-title", Static).update(escape(title))
        foot = f"[$faint]new chats ›[/] [b]{escape(self.label(self.agent))}[/] [$faint]^O[/]"
        if sb.get("msg"):
            foot += f"\n[$faint]{escape(sb['msg'])}[/]"
        self.query_one("#side-foot", Static).update(foot)
        pr = self.query_one("#prompt", Prompt)
        pr.border_title = f"message {escape(self.label(agent))}"
        pr.border_subtitle = "Enter send · Alt+Enter new line · ↑ last message"

    def apply_conv(self, c):
        if not self.conv or c.get("id") != self.conv.get("id"):
            return
        self.conv = c
        self.render_conv(scroll_end=None)
        self.update_chrome()

    def following(self):
        """True while the transcript is pinned to the newest output (Textual's anchor: it
        lets go when you scroll up, and holds again once you scroll back to the end)."""
        log = self.query_one("#log", VerticalScroll)
        return log.is_anchored and not getattr(log, "_anchor_released", False)

    def render_conv(self, scroll_end, rebuild=False):
        """Bring the transcript in line with self.conv, touching only what changed.
        scroll_end: True pins the view to the end; None leaves scrolling to the anchor."""
        log = self.query_one("#log", VerticalScroll)
        cid = self.conv["id"] if self.conv else None
        msgs = self.conv.get("messages", []) if self.conv else []
        with self.batch_update():
            if rebuild or cid != self.view_conv:
                log.remove_children()
                self.views = []
                self.view_conv = cid
            if not msgs:
                if not self.views:
                    log.remove_children()
                    log.mount(Static(self.welcome(), classes="empty"))
                    self.views = [None]
            else:
                if self.views == [None]:
                    log.remove_children()
                    self.views = []
                new = []
                for i, m in enumerate(msgs):
                    v = self.views[i] if i < len(self.views) else None
                    kind = {"user": UserMsg, "assistant": Turn}.get(m["role"], SystemMsg)
                    if v is not None and isinstance(v, kind):
                        if isinstance(v, Turn):
                            v.apply(m)
                        continue
                    if i < len(self.views):  # different message at this position: rebuild tail
                        for old in self.views[i:]:
                            old.remove()
                        self.views = self.views[:i]
                    w = Turn(m, self.label(m.get("agent")), self.expanded) if kind is Turn else kind(m)
                    self.views.append(w)
                    new.append(w)
                for old in self.views[len(msgs):]:
                    old.remove()
                del self.views[len(msgs):]
                if new:
                    log.mount_all(new)
        if scroll_end:
            log.anchor()
            self.unread = False
        elif scroll_end is None and msgs and not self.following():
            self.unread = True
        self.sync_spinner()

    # ---- the spinner: the only timer, and only while a turn works
    def running_turn(self):
        if not self.conv:
            return None
        for m in reversed(self.conv.get("messages", [])):
            if m.get("role") == "assistant" and m.get("status") in ("running", "queued"):
                return m
        return None

    def sync_spinner(self):
        busy = self.running_turn()
        if busy and not self.spinner:
            self.spinner = self.set_interval(1 / 10, self.spin)
        elif not busy and self.spinner:
            self.spinner.stop()
            self.spinner = None
        self.spin()

    def spin(self):
        self.tick += 1
        busy = self.running_turn()
        status = self.query_one("#status", Static)
        if not busy:
            status.update("[$primary]↓ new output · End jumps there[/]" if self.unread else "")
            return
        s = SPIN[self.tick % len(SPIN)]
        if busy.get("status") == "queued":
            status.update(f"[$faint]{s} waiting for the previous turn to finish · Ctrl+X cancels[/]")
        else:
            status.update(f"[$primary]{s}[/] [$muted]{escape(self.label(busy.get('agent')))} is working[/]"
                          f" [$faint]· {clock(busy.get('started'))} · Ctrl+X stops"
                          f"{' · ↓ new output (End)' if self.unread else ''}[/]")
        if self.views and isinstance(self.views[-1], Turn) and self.views[-1].running:
            self.views[-1].set_head(s)

    # ---- events
    @on(ListView.Selected, "#chats")
    def chat_selected(self, ev):
        if ev.item.name:
            self.open_conv(ev.item.name)
            self.query_one("#prompt").focus()

    @work(thread=True, exclusive=True, group="open")
    def open_conv(self, cid):
        c = self.api.get(f"/api/conv/{cid}")
        if "error" in c:
            self.call_from_thread(self.notify, c["error"], severity="error")
            return
        self.call_from_thread(self.show_conv, c)

    def show_conv(self, c):
        self.conv = c
        self.agent = c.get("agent", self.agent)
        self.unread = False
        self.render_conv(scroll_end=True)
        self.apply_state(self.state)
        self.watch_conv(c["id"], c.get("rev", -1))

    def action_send(self):
        ta = self.query_one("#prompt", Prompt)
        text = ta.text.strip()
        if not text:
            return
        if self.running_turn():
            self.notify("Still working on the last message. Ctrl+X stops it.", severity="warning")
            return
        ta.clear()
        self.last_sent = text
        self.send(text, self.conv["id"] if self.conv else None)

    @work(thread=True, group="send")
    def send(self, text, cid):
        if not cid:
            c = self.api.post("/api/new", {"agent": self.agent})
            if "error" in c:
                self.call_from_thread(self.send_failed, text, c["error"])
                return
            cid = c["id"]
            self.call_from_thread(self.show_conv, c)
        r = self.api.post("/api/send", {"conv": cid, "text": text})
        if "error" in r:
            self.call_from_thread(self.send_failed, text, r["error"])

    def send_failed(self, text, err):
        ta = self.query_one("#prompt", Prompt)
        if not ta.text:
            ta.load_text(text)
        self.notify(err, severity="error", title="Not sent")

    def action_new_chat(self):
        self.workers.cancel_group(self, "conv")
        self.conv = None
        self.render_conv(scroll_end=False)
        self.apply_state(self.state)
        self.query_one("#chats", ListView).index = None
        self.query_one("#prompt").focus()

    def action_chat_next(self, step=1):
        lv = self.query_one("#chats", ListView)
        ids = [i.name for i in lv.children]
        if not ids:
            return
        cur = ids.index(self.conv["id"]) if self.conv and self.conv["id"] in ids else -1
        nxt = ids[(cur + step) % len(ids)] if cur >= 0 else ids[0]
        self.open_conv(nxt)

    def action_chat_prev(self):
        self.action_chat_next(-1)

    def action_log_page(self, n):
        log = self.query_one("#log", VerticalScroll)
        log.scroll_relative(y=n * max(1, log.size.height - 3), animate=False)
        self.call_after_refresh(self.clear_unread)

    def clear_unread(self):
        if self.following():
            self.unread = False
            self.spin()

    def action_log_end(self):
        log = self.query_one("#log", VerticalScroll)
        log.anchor()
        self.unread = False
        self.spin()

    def action_toggle_side(self):
        self.query_one("#side").toggle_class("hidden")

    def action_pick_agent(self):
        opts = [(k, f"{a['label']}{'' if a['installed'] else '  · not installed'}")
                for k, a in self.state.get("agents", {}).items()]

        def done(k):
            if k:
                self.agent = k
                if self.conv and self.conv.get("messages"):
                    self.notify(f"New chats will use {self.label(k)}. Ctrl+N starts one.")
                elif self.conv:
                    self.conv = None  # empty chat: just start the next one with this assistant
                    self.render_conv(scroll_end=False)
                self.update_chrome()
                if not self.conv:
                    self.render_conv(scroll_end=False, rebuild=True)
        self.push_screen(Picker("assistant", opts, self.agent), done)

    def action_stop(self):
        t = self.running_turn()
        if t:
            self.bg_post("/api/stop", {"turn": t["turn"]}, "Stopping…")

    @work(thread=True)
    def bg_post(self, path, body, ok_msg=None):
        r = self.api.post(path, body)
        if "error" in r:
            self.call_from_thread(self.notify, r["error"], severity="error")
        elif ok_msg:
            self.call_from_thread(self.notify, ok_msg)
        return r

    def last_turn(self, with_changes=False):
        if not self.conv:
            return None
        for m in reversed(self.conv.get("messages", [])):
            if m.get("role") == "assistant" and (not with_changes or m.get("changes") or m.get("system")):
                return m
        return None

    def action_diff(self):
        t = self.last_turn(with_changes=True)
        if not t:
            self.notify("Nothing changed in this chat yet.")
            return
        self.load_diff(t["turn"])

    @work(thread=True, exclusive=True, group="diff")
    def load_diff(self, tid):
        r = self.api.get(f"/api/diff/{tid}", timeout=30)
        self.call_from_thread(self.push_screen, DiffView(r.get("diff") or r.get("error", "")))

    def action_undo(self):
        t = self.last_turn(with_changes=True)
        if not t or t.get("undone"):
            self.notify("Nothing to undo in this chat.")
            return
        n = len(t.get("changes") or []) + len((t.get("system") or {}).get("files") or [])

        def done(yes):
            if yes:
                self.bg_post("/api/undo", {"turn": t["turn"]}, "Undone.")
        self.push_screen(Confirm("undo", f"Put back the [b]{n} file{'s' if n != 1 else ''}[/] the last turn "
                                 f"changed?" + ("\n[$warning]It also changed the system, so this asks for "
                                                "your password.[/]" if t.get("system") else "")), done)

    def action_access(self):
        cur = self.state.get("access", "system")
        new = "sandbox" if cur == "system" else "system"
        q = ("Switch to the [b]sandbox[/]?\n[$muted]Assistants can then only change your home folder, no root.[/]"
             if new == "sandbox" else
             "Switch to [b]system access[/]?\n[$muted]Assistants may change the whole system; "
             "root changes ask for your password.[/]")

        def done(yes):
            if yes:
                self.bg_post("/api/access", {"access": new})
        self.push_screen(Confirm("access", q), done)

    def action_login(self):
        self.bg_post("/api/login", {"agent": self.conv["agent"] if self.conv else self.agent},
                     "Opened a terminal to sign in.")

    def action_expand(self):
        self.expanded = not self.expanded
        for v in self.views:
            if isinstance(v, Turn):
                v.apply(v.m, expanded=self.expanded)

    def action_delete_chat(self):
        if not self.conv:
            return
        cid = self.conv["id"]

        def done(yes):
            if yes:
                self.bg_post("/api/rename", {"conv": cid, "delete": True})
                self.action_new_chat()
        self.push_screen(Confirm("delete chat", "Delete this chat from the list?\n"
                                 "[$muted]Its undo history stays.[/]"), done)

    def on_key(self, event):
        # Single-key shortcuts when the prompt isn't focused (reading the transcript).
        if isinstance(self.focused, Prompt) or self.screen is not self.screen_stack[0]:
            return
        keys = {"d": self.action_diff, "u": self.action_undo, "e": self.action_expand,
                "n": self.action_new_chat, "i": lambda: self.query_one("#prompt").focus(),
                "slash": lambda: self.query_one("#prompt").focus()}
        if event.key in keys:
            event.stop()
            keys[event.key]()


def run(port, theme=None, theme_file=None):
    Archpilot(port, theme=theme, theme_file=theme_file).run()
