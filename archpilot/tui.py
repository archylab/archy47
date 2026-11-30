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
  * Rendering is incremental: each message keeps its widgets, a streaming turn only
    re-renders the parts whose content changed, and Markdown renders are cached.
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
from rich.markdown import CodeBlock, Heading, Markdown as RichMarkdown
from rich.panel import Panel
from rich.syntax import Syntax
from rich.text import Text
from rich.theme import Theme as RichTheme
from textual import on, work
from textual.app import App, ComposeResult, SystemCommand
from textual.binding import Binding
from textual.containers import Grid, Horizontal, Vertical, VerticalScroll
from textual.markup import escape
from textual.screen import ModalScreen
from textual.theme import Theme
from textual.widgets import Input, OptionList, Static, TextArea
from textual.widgets.option_list import Option
from textual.worker import get_current_worker

STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "archpilot"
SPIN = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
LONG_POLL = 25          # seconds the server may hold a request
STEPS_LIVE = 3          # steps shown while a turn works (all of them once expanded)

SUGGESTIONS = [
    ("Make the window gaps smaller", "layout"),
    ("Install VS Code and theme it to match", "apps"),
    ("Switch the accent colour to ocean blue", "look"),
    ("Show battery percentage in the bar", "shell"),
]

COMMANDS = [  # slash commands typed in the prompt
    ("new", "start a new chat", "new_chat"),
    ("diff", "show what the last turn changed", "diff"),
    ("undo", "undo the last turn that changed something", "undo"),
    ("agent", "pick the assistant", "pick_agent"),
    ("access", "system access ⇄ home-only sandbox", "access"),
    ("steps", "show or hide every step", "expand"),
    ("login", "sign in to the assistant", "login"),
    ("delete", "delete this chat from the list", "delete_chat"),
    ("help", "keys and commands", "help"),
]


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


def palette(colors, mode="dark"):
    """Hex colours for the parts drawn with Rich (assistant text), from the theme."""
    g = (colors or {}).get
    return {"primary": g("primary", "#ffb3b6"), "accent": g("tertiary", "#e6c08d"),
            "error": g("error", "#ffb4ab"), "warning": g("tertiary", "#e6c08d"),
            "success": "#9bd4a0" if mode != "light" else "#2e7d32",
            "fg": g("on_surface", "#f0dede"), "muted": g("on_surface_variant", "#d7c1c2"),
            "faint": g("outline", "#9f8c8c"), "line": g("outline_variant", "#524343"),
            "code_bg": g("surface_container", "#271d1e")}


PAL = palette({})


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
        "markdown.table.header": f"bold {p}",
    })


class LeftHeading(Heading):
    LEVEL_ALIGN = {}  # Rich centres h1/h2; in a chat every heading sits on the left.


class FramedCode(CodeBlock):
    """Code blocks in a rounded frame, titled with their language."""

    def __rich_console__(self, console, options):
        code = str(self.text).rstrip()
        syntax = Syntax(code, self.lexer_name, theme=self.theme, word_wrap=True,
                        background_color="default")
        title = Text(f" {self.lexer_name} ", PAL["faint"]) if self.lexer_name != "text" else None
        yield Panel(syntax, box=ROUNDED, border_style=PAL["line"], title=title, title_align="right",
                    padding=(0, 1))


class ChatMarkdown(RichMarkdown):
    elements = {**RichMarkdown.elements, "heading_open": LeftHeading, "fence": FramedCode,
                "code_block": FramedCode}


@lru_cache(maxsize=512)
def md(text):
    return ChatMarkdown(text, code_theme="ansi_dark", hyperlinks=True)


# ------------------------------------------------------------------ formatting

def ago(ts):
    s = max(0, time.time() - (ts or 0))
    for n, u in ((86400 * 7, "w"), (86400, "d"), (3600, "h"), (60, "m")):
        if s >= n:
            return f"{int(s // n)}{u}"
    return "now"


def day_group(ts):
    now = time.localtime()
    start = time.mktime((now.tm_year, now.tm_mon, now.tm_mday, 0, 0, 0, 0, 0, -1))
    ts = ts or 0
    if ts >= start:
        return "Today"
    if ts >= start - 86400:
        return "Yesterday"
    if ts >= start - 6 * 86400:
        return "This week"
    return "Older"


def clock(a, b=None):
    if not a:
        return ""
    s = int((b or time.time()) - a)
    return f"{s // 60}m {s % 60:02d}s" if s >= 60 else f"{s}s"


def plural(n, word):
    return f"{n} {word}{'' if n == 1 else 's'}"


EDIT_WORDS = ("edit", "write", "multiedit", "notebookedit", "update", "add", "delete")
READ_WORDS = ("read", "ls", "view", "cat")
FIND_WORDS = ("grep", "glob", "search", "find")


def step_kind(text):
    if text.startswith("$ "):
        return "command"
    low = text.partition(" ")[0].lower()
    if low in EDIT_WORDS:
        return "edit"
    if low in READ_WORDS:
        return "read"
    if low in FIND_WORDS:
        return "search"
    if low.startswith("web") or low == "fetch":
        return "web"
    return "other"


GLYPH = {"command": "❯", "edit": "✎", "read": "◌", "search": "⌕", "web": "⊕", "other": "·"}


def step_markup(text):
    k = step_kind(text)
    g = f"[$accent]{GLYPH[k]}[/]" if k in ("command", "edit") else f"[$faint]{GLYPH[k]}[/]"
    if k == "command":
        return f"{g} [$foreground]{escape(text[2:])}[/]"
    head, _, rest = text.partition(" ")
    return f"{g} [$muted]{escape(head)}[/]" + (f" [$foreground]{escape(rest)}[/]" if rest else "")


def steps_summary(steps):
    counts = {}
    for s in steps:
        k = step_kind(s)
        counts[k] = counts.get(k, 0) + 1
    words = {"command": "command", "edit": "edit", "read": "read", "search": "search", "web": "web lookup"}
    bits = [plural(counts[k], w) for k, w in words.items() if counts.get(k)]
    return " · ".join(bits)


STATUS = {"done": ("$success", "●", "done"), "failed": ("$error", "●", "failed"),
          "stopped": ("$warning", "●", "stopped"), "queued": ("$faint", "○", "queued"),
          "running": ("$primary", None, "working")}


def keycap(key, label, colour="$primary"):
    return f"[b {colour} on $raised] {key} [/] [$muted]{label}[/]"


# ------------------------------------------------------------------ transcript widgets

class UserMsg(Horizontal):
    """Your message: a bubble on the right."""

    def __init__(self, m):
        super().__init__(classes="user-row")
        self.bubble = Static(Text(m["text"]), classes="bubble")

    def compose(self) -> ComposeResult:
        yield self.bubble


class SystemMsg(Static):
    def __init__(self, m):
        text = m.get("text", "")
        super().__init__(f"[$warning]↶[/] {escape(text)}", classes="sysmsg")


class StepsLine(Static):
    """The steps a turn took: one summary line, or the full list (click to toggle)."""

    def on_click(self):
        turn = self.parent
        if isinstance(turn, Turn):
            turn.toggle_steps()


class Turn(Vertical):
    """One assistant turn: head (status), steps, what it said, and a card with what it
    changed. Each part re-renders only when its own content changes."""

    def __init__(self, m, agent_label, expanded):
        super().__init__(classes="turn")
        self.m = m
        self.agent_label = agent_label
        self.expanded_all = expanded
        self.expanded = False
        self.ready = False
        self.sigs = {}
        self.head = Static(classes="turn-head")
        self.steps = StepsLine(classes="steps")
        self.say = Static(classes="say")
        self.err = Static(classes="err")
        self.card = Static(classes="card")

    def compose(self) -> ComposeResult:
        yield self.head
        yield self.steps
        yield self.say
        yield self.err
        yield self.card

    def on_mount(self):
        self.ready = True
        self.apply(self.m)

    @property
    def running(self):
        return self.m.get("status") in ("running", "queued")

    def toggle_steps(self):
        self.expanded = not self.expanded
        self.apply(self.m)

    def set_head(self, spin=""):
        m = self.m
        colour, icon, word = STATUS.get(m.get("status", ""), ("$primary", None, m.get("status", "")))
        icon = icon or spin or SPIN[0]
        t = f"[{colour}]{icon}[/] [b]{escape(self.agent_label)}[/]  [$faint]{word}"
        if m.get("started"):
            t += f" · {clock(m.get('started'), m.get('finished'))}"
        self.head.update(t + "[/]")

    def _changed(self, key, sig):
        if self.sigs.get(key) == sig:
            return False
        self.sigs[key] = sig
        return True

    def apply(self, m, expanded=None):
        self.m = m
        if expanded is not None:
            self.expanded_all = expanded
        if not self.ready:  # on_mount renders it
            return
        self.set_head()
        parts = m.get("parts", [])
        steps = [p["text"] for p in parts if p["kind"] == "activity"]
        texts = [p["text"] for p in parts if p["kind"] == "text"]
        running = self.running
        open_ = self.expanded or self.expanded_all

        if self._changed("steps", (len(steps), steps[-1] if steps else None, running, open_)):
            self.steps.display = bool(steps)
            if steps:
                if running or open_:
                    shown = steps if open_ else steps[-STEPS_LIVE:]
                    hidden = len(steps) - len(shown)
                    arrow = "▾" if open_ else "▸"
                    rows = [f"[$faint]{arrow} {plural(len(steps), 'step')}"
                            f"{f' · {hidden} hidden' if hidden else ''}[/]"]
                    for i, s in enumerate(shown):
                        tee = "└" if i == len(shown) - 1 else "├"
                        rows.append(f"[$line]{tee}[/] {step_markup(s)}")
                    self.steps.update("\n".join(rows))
                else:
                    self.steps.update(f"[$faint]▸ {plural(len(steps), 'step')} · "
                                      f"{escape(steps_summary(steps))}[/]")

        body = "\n\n".join(texts)
        if self._changed("say", (body, running and not parts)):
            if body:
                self.say.update(md(body))
            elif running and not parts:
                self.say.update("[$faint]thinking…[/]")
            self.say.display = bool(body) or (running and not parts)

        if self._changed("err", m.get("error")):
            self.err.display = bool(m.get("error"))
            if m.get("error"):
                self.err.border_title = "error"
                self.err.update(Text(str(m["error"]).strip()))

        sig = (json.dumps(m.get("changes")), json.dumps(m.get("system")), json.dumps(m.get("checks")),
               bool(m.get("undone")), m.get("status"))
        if self._changed("card", sig):
            self.render_card(m)

    def render_card(self, m):
        ch = m.get("changes") or []
        sysc = m.get("system") or {}
        checks = m.get("checks") or []
        undone = bool(m.get("undone"))
        tid = m.get("turn", "")
        files = [f"~/{c['path']}" for c in ch] + list(sysc.get("files") or [])
        inst, rem = sysc.get("installed") or [], sysc.get("removed") or []
        if not (files or inst or rem or checks):
            self.card.display = False
            return
        rows = [f"[$accent]✎[/] {escape(f)}" for f in files[:8]]
        if len(files) > 8:
            rows.append(f"[$faint]… {len(files) - 8} more[/]")
        rows += [f"[$success]+[/] {escape(p)} [$faint]package[/]" for p in inst]
        rows += [f"[$error]−[/] {escape(p)} [$faint]package[/]" for p in rem]
        for c in checks:
            ok = c.get("ok")
            line = f"{'[$success]✓' if ok else '[$error]✗'}[/] {escape(c.get('name', ''))}"
            if not ok and c.get("output"):
                line += f"\n  [$faint]{escape(str(c['output']).strip()[:300])}[/]"
            rows.append(line)
        if files or inst or rem:
            if undone:
                rows.append("\n[$warning]↶ undone[/]")
            elif not self.running:
                rows.append(f"\n[@click=app.turn_diff('{tid}')]◇ view diff[/]   "
                            f"[@click=app.turn_undo('{tid}')]↶ undo[/]")
            bits = [plural(len(files), "file")] if files else []
            if inst or rem:
                bits.append(plural(len(inst) + len(rem), "package"))
            self.card.border_title = "changed " + ", ".join(bits)
        else:
            self.card.border_title = "checks"
        self.card.set_class(undone, "undone")
        self.card.update("\n".join(rows))
        self.card.display = True


class Pill(Static):
    """A top-bar label that runs an app action when clicked."""

    def __init__(self, action, **kw):
        super().__init__("", **kw)
        self.action = action

    async def on_click(self):
        await self.app.run_action(self.action)


class Suggestion(Static):
    def __init__(self, n, text, tag):
        super().__init__(f"[$faint]{escape(tag)}[/]\n{escape(text)}\n[$line]alt+{n}[/]", classes="suggestion")
        self.text = text

    def on_click(self):
        self.app.use_suggestion(self.text)


class Welcome(Vertical):
    def __init__(self, agent_label):
        super().__init__(classes="welcome")
        self.agent_label = agent_label

    def compose(self) -> ComposeResult:
        yield Static("[b $primary]◆[/]", classes="welcome-mark")
        yield Static("[b]What should change?[/]", classes="welcome-title")
        yield Static(f"[$muted]Ask {escape(self.agent_label)} in plain words. It changes your setup, "
                     "then shows you exactly what it did.[/]", classes="welcome-sub")
        with Grid(classes="suggestions"):
            for i, (text, tag) in enumerate(SUGGESTIONS, 1):
                yield Suggestion(i, text, tag)
        yield Static("[$faint]Every turn is snapshotted, so any change can be undone, even from a TTY:"
                     " [/][$muted]archpilot undo[/][$faint].\nAnything that needs root asks for your "
                     "password first.[/]", classes="welcome-foot")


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
            yield OptionList(*[Option(label, id=oid) for oid, label in self.options])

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

    def __init__(self, title, question, yes="yes"):
        super().__init__()
        self.title_text = title
        self.q = question
        self.yes = yes

    def compose(self) -> ComposeResult:
        with Vertical(classes="modal") as v:
            v.border_title = self.title_text
            yield Static(self.q, classes="modal-body")
            yield Static(f"[@click=screen.yes]{keycap('y', self.yes)}[/]    "
                         f"[@click=screen.no]{keycap('n', 'cancel', '$muted')}[/]", classes="modal-keys")

    def action_yes(self):
        self.dismiss(True)

    def action_no(self):
        self.dismiss(False)


class Help(ModalScreen):
    BINDINGS = [Binding("escape,q,question_mark,f1", "dismiss", "Close")]

    def compose(self) -> ComposeResult:
        keys = [("Enter", "send"), ("Alt+Enter", "new line"), ("↑", "last message (empty prompt)"),
                ("/", "commands in the prompt"), ("Ctrl+P", "command palette"),
                ("Ctrl+N", "new chat"), ("Alt+↑ ↓", "previous / next chat"), ("Ctrl+F", "find a chat"),
                ("Ctrl+O", "pick the assistant"), ("Ctrl+X", "stop the running turn"),
                ("Ctrl+D", "diff of the last change"), ("Ctrl+U", "undo the last change"),
                ("Ctrl+E", "show every step"), ("Ctrl+S", "system access ⇄ sandbox"),
                ("Ctrl+B", "hide the chat list"), ("PgUp PgDn End", "scroll the chat"),
                ("Ctrl+Q", "quit (the server keeps running)")]
        rows = "\n".join(f"[b $primary]{k:<14}[/] [$muted]{escape(v)}[/]" for k, v in keys)
        cmds = "\n".join(f"[b $accent]/{c:<13}[/] [$muted]{escape(d)}[/]" for c, d, _ in COMMANDS)
        with Vertical(classes="modal help") as v:
            v.border_title = "keys"
            v.border_subtitle = "Esc close"
            yield Static(rows + "\n\n" + cmds)


def colour_diff(diff):
    """A unified diff as Textual markup, in the theme's colours."""
    rows, adds, dels, files = [], 0, 0, 0
    for line in diff.splitlines():
        e = escape(line)
        if line.startswith("diff --git"):
            files += 1
            name = line.split(" b/", 1)[-1] if " b/" in line else line[11:]
            rows += ["", f"[b $primary on $raised] {escape(name)} [/]"]
        elif line.startswith(("index ", "--- ", "+++ ", "new file", "deleted file", "similarity")):
            continue
        elif line.startswith("@@"):
            rows.append(f"[$faint]{e}[/]")
        elif line.startswith("+"):
            adds += 1
            rows.append(f"[$success on $success 8%]{e}[/]")
        elif line.startswith("-"):
            dels += 1
            rows.append(f"[$error on $error 8%]{e}[/]")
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
            v.border_title = (f"changes · {plural(files, 'file')} · "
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
    """Enter sends; Alt+Enter or Ctrl+J adds a new line; Up on an empty prompt recalls;
    Tab completes a /command; End with nothing left to move past jumps the chat to its
    newest output (the "End jumps there" hint works while typing)."""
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
        if event.key == "end" and (not self.text or self.cursor_location == self.document.end):
            event.prevent_default()
            event.stop()
            self.app.action_log_end()
            return
        if event.key == "tab" and self.text.startswith("/") and "\n" not in self.text:
            hits = [c for c, _, _ in COMMANDS if c.startswith(self.text[1:].strip())]
            if hits:
                event.prevent_default()
                event.stop()
                self.load_text("/" + hits[0])
                self.move_cursor(self.document.end)
                return
        await super()._on_key(event)


# ------------------------------------------------------------------ app

class Archpilot(App):
    TITLE = "archpilot"
    CSS = """
    Screen { background: $background; }

    #top { height: 1; background: $panel; padding: 0 1; }
    #brand { width: auto; color: $primary; text-style: bold; padding: 0 1; }
    #chat-title { width: 1fr; color: $muted; text-overflow: ellipsis; }
    .pill { width: auto; padding: 0 1; margin-left: 1; }
    .pill:hover { text-style: reverse; }
    #agent-pill { background: $primary 18%; color: $primary; }
    #access-pill { background: $warning 18%; color: $warning; }
    #access-pill.sandbox { background: $success 18%; color: $success; }
    #conn-pill { background: $error 25%; color: $error; display: none; }
    #conn-pill.offline { display: block; }

    #side { width: 34; background: $surface; border-right: vkey $line; }
    #side.hidden { display: none; }
    #filter { margin: 1 1 0 1; height: 3; border: round $line; background: $surface; padding: 0 1; }
    #filter:focus { border: round $primary; }
    #chats { background: $surface; height: 1fr; border: none; padding: 0 1; margin-top: 1;
             scrollbar-size-vertical: 1; scrollbar-color: $line; scrollbar-background: $surface; }
    #chats:focus { border: none; }
    #chats > .option-list--option { padding: 0 1; }
    #chats > .option-list--option-highlighted { background: $raised; }
    #chats:focus > .option-list--option-highlighted { background: $primary 22%; }
    #chats > .option-list--option-hover { background: $raised 60%; }
    #chats > .option-list--option-disabled { color: $faint; text-style: bold; }
    #new-chat { height: 3; margin: 0 1 1 1; padding: 0 1; content-align: left middle;
                border: round $line; color: $muted; link-color: $primary; link-style: bold; }
    #new-chat:hover { border: round $primary; color: $foreground; }
    #side-foot { height: auto; padding: 0 2 1 2; color: $faint; }

    #main { width: 1fr; }
    #log { height: 1fr; padding: 0 2; scrollbar-size-vertical: 1; scrollbar-color: $line;
           scrollbar-color-hover: $faint; scrollbar-color-active: $primary;
           scrollbar-background: $background; scrollbar-background-hover: $background;
           scrollbar-background-active: $background; align-horizontal: center; }
    #log > * { max-width: 108; }

    .welcome { height: auto; padding: 2 2 1 2; }
    .welcome-mark { color: $primary; text-style: bold; }
    .welcome-title { margin-top: 1; color: $foreground; }
    .welcome-sub { margin-bottom: 1; }
    .suggestions { grid-size: 2; grid-gutter: 1 2; height: auto; margin: 1 0; grid-rows: 5; }
    .suggestion { height: 5; padding: 0 1; border: round $line; background: $surface; }
    .suggestion:hover { border: round $primary; background: $panel; }
    .welcome-foot { margin-top: 1; }

    .user-row { height: auto; margin: 1 0 0 0; align-horizontal: right; }
    .bubble { width: auto; max-width: 80%; height: auto; padding: 0 2; background: $primary 16%;
              color: $foreground; border: round $primary 40%; }
    .sysmsg { height: auto; margin: 1 0 0 0; padding: 0 1; color: $muted; background: $warning 8%;
              border-left: outer $warning; }
    .turn { height: auto; margin: 1 0 0 0; }
    .turn-head { height: 1; color: $muted; }
    .steps { height: auto; padding: 0 0 0 2; color: $muted; }
    .steps:hover { background: $panel; }
    .say { height: auto; padding: 1 0 0 2; }
    .err { height: auto; margin: 1 0 0 2; padding: 0 1; color: $error; border: round $error 60%;
           border-title-color: $error; display: none; }
    .card { height: auto; margin: 1 0 0 2; padding: 0 1; border: round $accent 50%; display: none;
            border-title-color: $accent; border-title-style: bold; link-color: $primary;
            link-style: bold; link-background-hover: $primary 22%; link-color-hover: $primary; }
    .card.undone { border: round $line; color: $faint; border-title-color: $faint; }

    #status { height: 1; padding: 0 3; color: $faint; }
    #prompt { height: auto; min-height: 3; max-height: 12; margin: 0 1 0 1; padding: 0 1;
              border: round $line; background: $surface; border-title-color: $faint;
              border-subtitle-color: $faint; }
    #prompt:focus { border: round $primary; border-title-color: $primary; }
    #prompt .text-area--cursor-line { background: transparent; }
    #hints { height: 1; padding: 0 1; background: $panel; color: $muted; link-style: none;
             link-background-hover: $raised; }

    .modal { width: 68; height: auto; max-height: 80%; padding: 1 2; background: $surface;
             border: round $primary; border-title-color: $primary; border-title-style: bold;
             border-subtitle-color: $faint; }
    .modal.wide { width: 92%; height: 88%; padding: 0 1; }
    .modal.help { width: 64; }
    .modal-body { height: auto; }
    .modal-keys { height: auto; margin-top: 1; link-style: none; }
    #diff { height: 1fr; scrollbar-size-vertical: 1; scrollbar-color: $line; }
    Picker, Confirm, DiffView, Help { align: center middle; background: $background 70%; }
    Picker OptionList { background: $surface; border: none; height: auto; max-height: 16; padding: 0; }
    Picker OptionList > .option-list--option-highlighted { background: $primary 22%; color: $foreground; }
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
        Binding("ctrl+f", "find_chat", "Find chat", priority=True),
        Binding("ctrl+e", "expand", "Steps", priority=True),
        Binding("ctrl+l", "login", "Sign in", priority=True),
        Binding("ctrl+w", "delete_chat", "Delete chat", priority=True),
        Binding("alt+up", "chat_next(-1)", "Previous chat", priority=True),
        Binding("alt+down", "chat_next(1)", "Next chat", priority=True),
        Binding("alt+1", "suggest(0)", show=False, priority=True),
        Binding("alt+2", "suggest(1)", show=False, priority=True),
        Binding("alt+3", "suggest(2)", show=False, priority=True),
        Binding("alt+4", "suggest(3)", show=False, priority=True),
        Binding("f1", "help", "Help", priority=True),
        Binding("pageup", "log_page(-1)", show=False, priority=True),
        Binding("pagedown", "log_page(1)", show=False, priority=True),
        Binding("end", "log_end", show=False),
        Binding("escape", "focus_prompt", show=False),
        Binding("ctrl+q", "quit", "Quit", priority=True),
    ]

    def __init__(self, port, theme=None, theme_file=None):
        super().__init__()
        self.api = Api(port)
        self.theme_fn = theme
        self.theme_file = Path(theme_file) if theme_file else None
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
        self.chat_rows = None
        self.chat_ids = []
        self.filter = ""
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
            yield Pill("app.pick_agent", id="agent-pill", classes="pill")
            yield Pill("app.access", id="access-pill", classes="pill")
        with Horizontal():
            with Vertical(id="side"):
                yield Input(placeholder="⌕ find a chat", id="filter")
                yield OptionList(id="chats")
                yield Pill("app.new_chat", id="new-chat")
                yield Static("", id="side-foot")
            with Vertical(id="main"):
                yield VerticalScroll(id="log")
                yield Static("", id="status")
                yield Prompt(id="prompt", placeholder="Ask archpilot to change your setup…")
        yield Static("", id="hints")

    def get_css_variables(self):
        # The stylesheet is parsed before on_mount applies the theme, so supply the
        # custom names from the start.
        return {**super().get_css_variables(), **extra_vars(getattr(self, "ap_colors", None))}

    def apply_theme(self):
        global PAL
        PAL = self.pal = palette(self.ap_colors, self.ap_mode)
        self.register_theme(theme_from(self.ap_colors, self.ap_mode))
        self.console.push_theme(markdown_styles(self.ap_colors))
        md.cache_clear()
        if self.theme == "archy47":
            self.refresh_css()
        self.theme = "archy47"

    def on_mount(self):
        self.query_one("#new-chat", Static).update("[b $primary]+[/] New chat  [$faint]Ctrl+N[/]")
        self.apply_theme()
        self.apply_state(self.state)
        self.render_conv(scroll_end=True)
        self.query_one("#prompt").focus()
        self.watch_state()
        if self.conv:
            self.watch_conv(self.conv["id"], self.conv.get("rev", -1))
        if self.theme_file:
            self.set_interval(2.0, self.check_theme)
        self.set_interval(30, lambda: self.apply_state(self.state, force=True))  # "2m ago" labels

    def get_system_commands(self, screen):
        for c, d, action in COMMANDS:
            yield SystemCommand(c.capitalize(), d, getattr(self, f"action_{action}"))
        yield SystemCommand("Find a chat", "Filter the chat list (Ctrl+F)", self.action_find_chat)
        yield SystemCommand("Toggle chat list", "Hide or show the sidebar (Ctrl+B)", self.action_toggle_side)
        yield from super().get_system_commands(screen)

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
            self.render_conv(scroll_end=False, rebuild=True)

    # ---- applying data
    def label(self, agent):
        return (self.state.get("agents", {}).get(agent) or {}).get("label", agent or "")

    def apply_state(self, st, force=False):
        self.state = st
        convs = [c for c in st.get("conversations", []) if not c.get("deleted")]
        if self.filter:
            convs = [c for c in convs if self.filter in (c.get("title") or "").lower()]
        cur = self.conv["id"] if self.conv else None
        rows, ids, group = [], [], None
        for c in convs:
            g = day_group(c.get("updated"))
            if g != group:
                group = g
                rows.append((f"#{g}", f"[$faint]{g.upper()}[/]", True))
            mark = "[$primary]▌[/]" if c["id"] == cur else " "
            busy = "[$primary]● [/]" if c.get("busy") else ""
            title = c.get("title") or "New chat"
            room = 26 - (2 if busy else 0)
            title = title if len(title) <= room else title[:room - 1].rstrip() + "…"
            rows.append((c["id"], f"{mark}{busy}[b]{escape(title)}[/]\n"
                                  f" [$faint]{escape(self.label(c.get('agent')))} · {ago(c.get('updated'))}[/]",
                         False))
            ids.append(c["id"])
        if rows != self.chat_rows or force:
            self.chat_rows = rows
            self.chat_ids = ids
            ol = self.query_one("#chats", OptionList)
            hl = ol.highlighted_option.id if ol.highlighted_option else None
            ol.clear_options()
            if rows:
                ol.add_options([Option(text, id=oid, disabled=dis) for oid, text, dis in rows])
            elif self.filter:
                ol.add_option(Option("[$faint]no chat matches[/]", id="#none", disabled=True))
            target = hl if hl in ids else cur
            if target in ids:
                ol.highlighted = ol.get_option_index(target)
        self.update_chrome()

    def update_chrome(self):
        st = self.state
        access = st.get("access", "system")
        sb = st.get("sandbox") or {}
        agent = self.conv["agent"] if self.conv else self.agent
        self.query_one("#agent-pill", Static).update(f"◆ {escape(self.label(agent))}")
        ap = self.query_one("#access-pill", Static)
        ap.update("⚠ system access" if access == "system" else "◇ sandbox")
        ap.set_class(access != "system", "sandbox")
        title = (self.conv or {}).get("title") or "New chat"
        self.query_one("#chat-title", Static).update(f"[$line]›[/] {escape(title)}")
        self.query_one("#side-foot", Static).update(escape(sb.get("msg", "")))
        pr = self.query_one("#prompt", Prompt)
        pr.border_title = f"message {escape(self.label(agent))}"
        pr.border_subtitle = "⏎ send · alt+⏎ new line · / commands"
        self.update_hints()

    def update_hints(self):
        busy = self.running_turn()
        t = self.last_turn(with_changes=True)
        keys = []
        if busy:
            keys.append(("^X", "stop", "stop"))
        elif t and not t.get("undone"):
            keys += [("^D", "diff", "diff"), ("^U", "undo", "undo")]
        keys += [("^N", "new", "new_chat"), ("^O", "assistant", "pick_agent"), ("^P", "commands", "command_palette"),
                 ("^B", "chats", "toggle_side"), ("F1", "keys", "help"), ("^Q", "quit", "quit")]
        self.query_one("#hints", Static).update(
            "  ".join(f"[@click=app.{a}]{keycap(k, l)}[/]" for k, l, a in keys))

    def apply_conv(self, c):
        if not self.conv or c.get("id") != self.conv.get("id"):
            return
        self.conv = c
        self.render_conv(scroll_end=None)
        self.update_chrome()

    def unseen(self):
        """New output the transcript doesn't show yet: unread, and something is below."""
        if not self.unread:
            return False
        log = self.query_one("#log", VerticalScroll)
        return log.max_scroll_y > 0 and log.scroll_y < log.max_scroll_y - 1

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
                    log.mount(Welcome(self.label(self.agent)))
                    self.views = [None]
                log.anchor(False)  # the welcome reads from the top, not pinned to the end
                log.scroll_home(animate=False)
                scroll_end = False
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
            self.call_after_refresh(self.spin)  # once laid out: is anything really below?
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
        text = self.query_one("#prompt", Prompt).text
        if text.startswith("/") and "\n" not in text:
            q = text[1:].strip()
            hits = [(c, d) for c, d, _ in COMMANDS if c.startswith(q)]
            status.update("  ".join(f"[b $accent]/{c}[/] [$faint]{escape(d)}[/]" for c, d in hits[:4])
                          or f"[$faint]no command /{escape(q)} · F1 lists them[/]")
            return
        if not busy:
            status.update("[$primary]↓ new output · End jumps there[/]" if self.unseen() else "")
            return
        s = SPIN[self.tick % len(SPIN)]
        steps = sum(1 for p in busy.get("parts", []) if p["kind"] == "activity")
        if busy.get("status") == "queued":
            status.update(f"[$faint]{s} waiting for the previous turn to finish · Ctrl+X cancels[/]")
        else:
            status.update(f"[$primary]{s}[/] [$muted]{escape(self.label(busy.get('agent')))} is working[/]"
                          f" [$faint]· {clock(busy.get('started'))}"
                          f"{' · ' + plural(steps, 'step') if steps else ''} · Ctrl+X stops"
                          f"{' · ↓ new output (End)' if self.unseen() else ''}[/]")
        if self.views and isinstance(self.views[-1], Turn) and self.views[-1].running:
            self.views[-1].set_head(s)

    @on(TextArea.Changed, "#prompt")
    def prompt_changed(self):
        self.spin()

    # ---- events
    @on(OptionList.OptionSelected, "#chats")
    def chat_selected(self, ev):
        oid = ev.option.id or ""
        if oid and not oid.startswith("#"):
            self.open_conv(oid)
            self.query_one("#prompt").focus()

    @on(Input.Changed, "#filter")
    def filter_changed(self, ev):
        self.filter = ev.value.strip().lower()
        self.apply_state(self.state)

    @on(Input.Submitted, "#filter")
    def filter_submitted(self):
        ol = self.query_one("#chats", OptionList)
        if self.chat_ids:
            self.open_conv(self.chat_ids[0])
        ol.focus() if not self.chat_ids else self.query_one("#prompt").focus()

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
        if text.startswith("/") and "\n" not in text:
            q = text[1:].strip().lower()
            hit = next((a for c, _, a in COMMANDS if c == q), None) or \
                next((a for c, _, a in COMMANDS if c.startswith(q)), None) if q else None
            if hit:
                ta.clear()
                getattr(self, f"action_{hit}")()
                return
            if " " not in text:
                self.notify(f"No command {text}. F1 lists them.", severity="warning")
                return
        if self.running_turn():
            self.notify("Still working on the last message. Ctrl+X stops it.", severity="warning")
            return
        ta.clear()
        self.last_sent = text
        self.query_one("#log", VerticalScroll).anchor()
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

    def use_suggestion(self, text):
        ta = self.query_one("#prompt", Prompt)
        ta.load_text(text)
        ta.move_cursor(ta.document.end)
        ta.focus()

    def action_suggest(self, n):
        if not (self.conv and self.conv.get("messages")) and n < len(SUGGESTIONS):
            self.use_suggestion(SUGGESTIONS[n][0])

    def action_new_chat(self):
        self.workers.cancel_group(self, "conv")
        self.conv = None
        self.render_conv(scroll_end=False)
        self.apply_state(self.state)
        self.query_one("#prompt").focus()

    def action_chat_next(self, step=1):
        ids = self.chat_ids
        if not ids:
            return
        cur = ids.index(self.conv["id"]) if self.conv and self.conv["id"] in ids else -1
        nxt = ids[(cur + step) % len(ids)] if cur >= 0 else ids[0]
        self.open_conv(nxt)

    def action_find_chat(self):
        side = self.query_one("#side")
        side.remove_class("hidden")
        self.query_one("#filter", Input).focus()

    def action_focus_prompt(self):
        f = self.query_one("#filter", Input)
        if f.has_focus and f.value:
            f.value = ""
        self.query_one("#prompt").focus()

    def action_log_page(self, n):
        log = self.query_one("#log", VerticalScroll)
        log.scroll_relative(y=n * max(1, log.size.height - 3), animate=False)
        self.call_after_refresh(self.clear_unread)

    def clear_unread(self):
        if self.following():
            self.unread = False
            self.spin()

    def action_log_end(self):
        self.query_one("#log", VerticalScroll).anchor()
        self.unread = False
        self.spin()

    def action_toggle_side(self):
        self.query_one("#side").toggle_class("hidden")

    def action_help(self):
        self.push_screen(Help())

    def action_pick_agent(self):
        opts = [(k, f"{'[$primary]●[/]' if k == self.agent else ' '} {escape(a['label'])}"
                    f"{'' if a['installed'] else '  [$faint]not installed[/]'}")
                for k, a in self.state.get("agents", {}).items()]

        def done(k):
            if k:
                self.agent = k
                if self.conv and self.conv.get("messages"):
                    self.notify(f"New chats will use {self.label(k)}. Ctrl+N starts one.")
                else:
                    self.conv = None  # empty chat: just start the next one with this assistant
                    self.render_conv(scroll_end=False, rebuild=True)
                self.update_chrome()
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

    def find_turn(self, tid):
        for m in (self.conv or {}).get("messages", []):
            if m.get("turn") == tid:
                return m
        return None

    def action_diff(self):
        t = self.last_turn(with_changes=True)
        if not t:
            self.notify("Nothing changed in this chat yet.")
            return
        self.load_diff(t["turn"])

    def action_turn_diff(self, tid):
        self.load_diff(tid)

    @work(thread=True, exclusive=True, group="diff")
    def load_diff(self, tid):
        r = self.api.get(f"/api/diff/{tid}", timeout=30)
        self.call_from_thread(self.push_screen, DiffView(r.get("diff") or r.get("error", "")))

    def action_undo(self):
        t = self.last_turn(with_changes=True)
        if not t or t.get("undone"):
            self.notify("Nothing to undo in this chat.")
            return
        self.confirm_undo(t)

    def action_turn_undo(self, tid):
        t = self.find_turn(tid)
        if t and not t.get("undone"):
            self.confirm_undo(t)

    def confirm_undo(self, t):
        n = len(t.get("changes") or []) + len((t.get("system") or {}).get("files") or [])

        def done(yes):
            if yes:
                self.bg_post("/api/undo", {"turn": t["turn"]}, "Undone.")
        self.push_screen(Confirm("undo", f"Put back the [b]{plural(n, 'file')}[/] this turn changed?"
                                 + ("\n[$warning]It also changed the system, so this asks for "
                                    "your password.[/]" if t.get("system") else ""), "undo"), done)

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
        self.push_screen(Confirm("access", q, "switch"), done)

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
                                 "[$muted]Its undo history stays.[/]", "delete"), done)

    def on_key(self, event):
        # Single-key shortcuts while reading the transcript (prompt and filter not focused).
        if isinstance(self.focused, (Prompt, Input)) or self.screen is not self.screen_stack[0]:
            return
        keys = {"d": self.action_diff, "u": self.action_undo, "e": self.action_expand,
                "n": self.action_new_chat, "i": self.action_focus_prompt,
                "slash": self.action_find_chat, "question_mark": self.action_help}
        if event.key in keys:
            event.stop()
            keys[event.key]()


def run(port, theme=None, theme_file=None):
    Archpilot(port, theme=theme, theme_file=theme_file).run()
