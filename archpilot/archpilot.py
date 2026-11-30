#!/usr/bin/env python3
"""archpilot: chat with Claude Code, Codex or Grok to change your Arch setup.

Safety model
  * Every agent runs inside bubblewrap: / is read-only, sudo cannot elevate
    (no_new_privs), personal folders and archpilot itself are read-only.
    Your dotfiles ($HOME, ~/.config, ~/.local) stay writable.
  * Before and after every turn your config files are snapshotted into a
    private git repo, so any turn can be undone (also from a TTY).
  * After a turn that touched ~/.config/hypr, Hyprland is reloaded and
    checked for config errors.

Usage
  archpilot               start the server if needed and open archpilot in its own app
                          window (set "open_with": "tui" for the terminal app instead)
  archpilot tui           run the terminal app here, in this terminal
  archpilot serve         run the server in the foreground
  archpilot history       list recent turns and what they changed
  archpilot diff TURN     show what a turn changed
  archpilot undo [TURN]   undo a turn (default: the latest one)
  archpilot snapshots     list snapshots
  archpilot restore SNAP  put every tracked file back to a snapshot
  archpilot stop          stop the background server
"""
import http.server
import json
import os
import secrets
import shlex
import shutil
import signal
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

HOME = Path.home()
APP_DIR = Path(__file__).resolve().parent
CONF_DIR = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "archpilot"
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "archpilot"
CONV_DIR = STATE_DIR / "conversations"
TURN_DIR = STATE_DIR / "turns"
SNAP_GIT = STATE_DIR / "snapshots.git"
PORT_DEFAULT = 47800
UI_DIR = APP_DIR / "ui"   # the web app, built from web/ (npm run build); committed
ASSET_TYPES = {".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8",
               ".svg": "image/svg+xml", ".woff2": "font/woff2", ".png": "image/png"}
# The page runs only its own bundle (plus the inline boot state) and talks only to this server.
CSP = ("default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; "
       "img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")

# ---------------------------------------------------------------- config

DEFAULT_CONFIG = {
    "port": PORT_DEFAULT,
    # How to show the UI: "app" = the web app (ui/, built from web/) in a plain browser
    # window (Chrome app mode, or a chrome-less Firefox window); "tui" = the terminal app in
    # its own window of `terminal` (app_id archy47.archpilot); "xdg-open"; or a shell
    # command with {url}.
    "open_with": "app",
    "terminal": "ghostty",
    # "system": assistants may change the whole system; anything that needs root goes
    # through pkexec, so you approve it in a password dialog. Packages and /etc are
    # tracked, and Undo reverses them too.
    # "sandbox": home folder only (bubblewrap); no root at all.
    "access": "system",
    "agents": {
        "claude": {
            "label": "Claude Code",
            "bin": "claude",
            "login": ["claude"],
            "new": ["-p", "{prompt}", "--output-format", "stream-json", "--verbose",
                    "--dangerously-skip-permissions"],
            "resume": ["-p", "{prompt}", "--resume", "{session}", "--output-format",
                       "stream-json", "--verbose", "--dangerously-skip-permissions"],
            "parser": "stream-json",
            "env": {"DISABLE_AUTOUPDATER": "1"},
        },
        "codex": {
            "label": "Codex",
            "bin": "codex",
            "login": ["codex", "login"],
            "new": ["exec", "--json", "--skip-git-repo-check",
                    "--dangerously-bypass-approvals-and-sandbox", "{prompt}"],
            "resume": ["exec", "--json", "--skip-git-repo-check",
                       "--dangerously-bypass-approvals-and-sandbox",
                       "resume", "{session}", "{prompt}"],
            "parser": "codex-json",
            "env": {},
        },
        "grok": {
            "label": "Grok",
            "bin": "grok",
            "login": ["grok", "login"],
            "new": ["-p", "{prompt}", "--output-format", "streaming-json", "--always-approve"],
            "resume": ["-p", "{prompt}", "--resume", "{session}", "--output-format",
                       "streaming-json", "--always-approve"],
            "parser": "stream-json",
            "env": {},
        },
        "antigravity": {
            "label": "Antigravity",
            "bin": "agy",
            "login": ["agy"],
            "new": ["-p", "{prompt}", "--output-format", "stream-json",
                    "--dangerously-skip-permissions"],
            "resume": ["-p", "{prompt}", "--conversation", "{session}", "--output-format",
                       "stream-json", "--dangerously-skip-permissions"],
            "parser": "stream-json",
            "env": {},
        },
    },
    # Paths (relative to $HOME) the agents may read but never write.
    "read_only": [
        ".config/archpilot", ".local/state/archpilot", ".local/share/archpilot",
        ".local/bin/archpilot", ".ssh", ".gnupg", ".password-store",
        ".mozilla", ".local/share/keyrings",
        "Desktop", "Documents", "Downloads", "Music", "Pictures", "Public",
        "Templates", "Videos", "Projects",
    ],
    # What gets snapshotted (relative to $HOME). "~dotfiles" = small files directly in $HOME.
    "track": [".config", ".local/bin", ".local/share/applications",
              ".local/share/dms", ".local/share/color-schemes", "~dotfiles"],
    "ignore": [
        ".config/chromium", ".config/google-chrome", ".config/BraveSoftware",
        ".config/vivaldi", ".config/discord", ".config/vesktop", ".config/Code",
        ".config/Code - OSS", ".config/VSCodium", ".config/Cursor", ".config/Slack",
        ".config/Signal", ".config/spotify", ".config/Electron", ".config/obsidian",
        ".config/pulse", ".config/session", ".config/libreoffice",
        ".config/archpilot/ff-profile", ".config/archpilot/chrome-profile",
    ],
    "ignore_dotfiles": [
        ".claude.json", ".claude.json.backup", ".bash_history", ".zsh_history",
        ".lesshst", ".viminfo", ".python_history", ".node_repl_history",
        ".wget-hsts", ".Xauthority", ".ICEauthority", ".sudo_as_admin_successful",
    ],
    "max_file_bytes": 2_000_000,
}

def machine_description():
    """What this machine is, for the assistants' prompt. The Archy47 installer writes
    /etc/archy47/hardware; elsewhere fall back to the firmware's model name."""
    try:
        text = open("/etc/archy47/hardware").read().strip()
        if text:
            return text
    except OSError:
        pass
    parts = []
    for f in ("sys_vendor", "product_name"):
        try:
            parts.append(open(f"/sys/class/dmi/id/{f}").read().strip())
        except OSError:
            pass
    return " ".join(p for p in parts if p) or "unknown"


GUIDE_PATH = Path("/usr/share/archy47/AGENTS.md")

RULES_SYSTEM = """Ground rules:
- You may change anything on this machine: dotfiles, themes, packages, services, /etc.
- For anything that needs root, run it with `pkexec` (e.g. `pkexec pacman -S --needed --noconfirm foo`).
  The user approves each one in a password dialog. Never use `sudo`: there is no terminal to type a password into.
  If they cancel the dialog, don't retry; say what you wanted to do and why.
- Prefer user-level changes when they do the job (~/.config, `systemctl --user`). Keep root commands few and specific.
- Personal files (Documents, Pictures, Downloads, Projects, ...) are not yours to change unless asked.
- Every turn is snapshotted: dotfiles, /etc, /usr/local and the package list. The user can undo the whole turn
  with one click, so don't create .bak files."""

RULES_SANDBOX = """Ground rules (enforced by a sandbox, so don't try to get around them):
- You have NO root. `sudo`, `pkexec`, `pacman -S`, system units and anything under /etc, /usr, /boot will fail.
- If something genuinely needs root, do everything else yourself, then end your reply with a section titled
  "Run this yourself" containing the exact commands in one ```bash block, and say what each one does.
- Personal folders (Documents, Pictures, Downloads, Projects, ...) are read-only for you.
- Every change you make is snapshotted and the user can undo your whole turn with one click."""

FALLBACK_GUIDE = """Desktop facts:
- Hyprland with a Lua config: ~/.config/hypr/hyprland.lua loads ~/.config/hypr/user/*.lua. Read ~/.config/hypr/AGENTS.md
  before editing it. Never edit ~/.config/hypr/dms/*.lua (DankMaterialShell writes those).
- DankMaterialShell (`dms`) is the bar, launcher and notifications; settings in ~/.config/dms/settings.json.
- Colours for everything: `archy47-theme <preset|#hex|wallpaper|dark|light>`.
- After editing Hyprland config run `hyprctl reload` then `hyprctl configerrors` and fix what it reports."""


def build_preamble(cfg):
    try:
        guide = GUIDE_PATH.read_text().strip()
    except OSError:
        guide = FALLBACK_GUIDE
    rules = RULES_SANDBOX if cfg.get("access") == "sandbox" else RULES_SYSTEM
    return (f"You are helping {os.environ.get('USER', 'the user')} with their Archy47 (Arch Linux) desktop. "
            f"You were opened from \"archpilot\", a chat window. Machine: {machine_description()}.\n\n"
            f"{rules}\n\n{guide}\n\n"
            "Way of working: make the smallest change that does what was asked, keep the existing structure and "
            "comments, check it works, then reply briefly in plain language with what you changed and how to try it. "
            "Ask a short question first if the request is ambiguous.\n\nThe request:\n")


def load_config():
    cfg = json.loads(json.dumps(DEFAULT_CONFIG))
    path = CONF_DIR / "config.json"
    if path.exists():
        try:
            user = json.loads(path.read_text())
        except Exception as e:  # keep working with defaults
            print(f"archpilot: ignoring broken {path}: {e}", file=sys.stderr)
            user = {}
        for k, v in user.items():
            if k == "agents" and isinstance(v, dict):
                for name, a in v.items():
                    cfg["agents"].setdefault(name, {}).update(a)
            else:
                cfg[k] = v
    return cfg


def save_user_setting(key, value):
    path = CONF_DIR / "config.json"
    try:
        user = json.loads(path.read_text()) if path.exists() else {}
    except ValueError:
        user = {}
    user[key] = value
    CONF_DIR.mkdir(parents=True, exist_ok=True)
    write_json(path, user)


DMS_COLORS = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "dms" / "dms-colors.json"
THEME_KEYS = ("primary", "on_primary", "primary_container", "on_primary_container", "secondary",
              "tertiary", "error", "surface", "surface_container_lowest", "surface_container_low",
              "surface_container", "surface_container_high", "surface_container_highest",
              "on_surface", "on_surface_variant", "outline", "outline_variant")


def current_theme():
    """The desktop's colours (DankMaterialShell, set by archy47-theme), so the UI matches."""
    try:
        d = json.loads(DMS_COLORS.read_text())
        c = d.get("colors") or {}
        c = c.get(d.get("mode", "dark"), c) if isinstance(c.get("dark"), dict) else c
        return {"mode": d.get("mode", "dark"), "mtime": DMS_COLORS.stat().st_mtime,
                "colors": {k: c[k] for k in THEME_KEYS if isinstance(c.get(k), str)}}
    except (OSError, ValueError, AttributeError):
        return {"mode": "dark", "mtime": 0, "colors": {}}


def ensure_dirs():
    for d in (CONF_DIR, STATE_DIR, CONV_DIR, TURN_DIR):
        d.mkdir(parents=True, exist_ok=True)
    os.chmod(STATE_DIR, 0o700)
    (CONF_DIR / "config.example.json").write_text(json.dumps(DEFAULT_CONFIG, indent=2) + "\n")


def write_json(path, obj):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(obj, indent=1))
    os.replace(tmp, path)


# ---------------------------------------------------------------- snapshots

def git(*args, env=None, input=None, check=True):
    e = dict(os.environ, GIT_DIR=str(SNAP_GIT), GIT_WORK_TREE=str(HOME),
             GIT_AUTHOR_NAME="archpilot", GIT_AUTHOR_EMAIL="archpilot@localhost",
             GIT_COMMITTER_NAME="archpilot", GIT_COMMITTER_EMAIL="archpilot@localhost")
    if env:
        e.update(env)
    # Paths are relative to the work tree, so run there whatever directory we started in.
    r = subprocess.run(["git", *args], env=e, input=input, capture_output=True, cwd=e["GIT_WORK_TREE"])
    if check and r.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)}: {r.stderr.decode(errors='replace')}")
    return r.stdout.decode(errors="replace")


def snap_init():
    if not (SNAP_GIT / "HEAD").exists():
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(SNAP_GIT)], check=True)
        git("config", "core.autocrlf", "false")
        git("config", "gc.auto", "256")


def tracked_files(cfg):
    ignore = {HOME / p for p in cfg["ignore"]}
    limit = cfg["max_file_bytes"]
    out = []
    for root in cfg["track"]:
        if root == "~dotfiles":
            for p in HOME.iterdir():
                if p.name.startswith(".") and p.name not in cfg["ignore_dotfiles"] \
                        and p.is_file() and not p.is_symlink() and p.stat().st_size <= limit:
                    out.append(p.name)
            continue
        base = HOME / root
        if not base.exists():
            continue
        for dirpath, dirs, files in os.walk(base):
            dp = Path(dirpath)
            dirs[:] = [d for d in dirs if dp / d not in ignore and d != ".git"]
            for f in files:
                p = dp / f
                try:
                    if p.is_symlink() or (p.is_file() and p.stat().st_size <= limit):
                        out.append(str(p.relative_to(HOME)))
                except OSError:
                    pass
    return sorted(set(out))


_snap_lock = threading.Lock()


def snapshot(cfg, message):
    """Record the current state of tracked files. Returns the commit id."""
    with _snap_lock:
        snap_init()
        with tempfile.TemporaryDirectory() as td:
            idx = {"GIT_INDEX_FILE": str(Path(td) / "index")}
            files = tracked_files(cfg)
            git("read-tree", "--empty", env=idx)
            if files:
                git("update-index", "--add", "-z", "--stdin", env=idx,
                    input=("\0".join(files) + "\0").encode())
            tree = git("write-tree", env=idx).strip()
        head = git("rev-parse", "-q", "--verify", "refs/heads/main", check=False).strip()
        if head and git("rev-parse", head + "^{tree}").strip() == tree:
            return head
        args = ["commit-tree", tree, "-m", message]
        if head:
            args += ["-p", head]
        commit = git(*args).strip()
        git("update-ref", "refs/heads/main", commit)
        return commit


def changed_files(a, b):
    if not a or not b or a == b:
        return []
    out = git("diff", "--name-status", "--no-renames", a, b)
    res = []
    for line in out.splitlines():
        st, _, path = line.partition("\t")
        res.append({"status": st[:1], "path": path})
    return res


def blob_of(commit, path):
    r = git("ls-tree", commit, "--", path, check=False).strip()
    if not r:
        return None, None
    meta, _ = r.split("\t", 1)
    mode, _typ, sha = meta.split()
    return mode, sha


def current_blob(path):
    p = HOME / path
    if p.is_symlink():
        return git("hash-object", "--stdin", input=os.readlink(p).encode()).strip()
    if not p.exists():
        return None
    return git("hash-object", "--no-filters", "--", str(p)).strip()


def write_from(commit, path):
    mode, sha = blob_of(commit, path)
    p = HOME / path
    if sha is None:
        if p.is_symlink() or p.exists():
            p.unlink()
        return
    data = subprocess.run(["git", "--git-dir", str(SNAP_GIT), "cat-file", "blob", sha],
                          capture_output=True, check=True).stdout
    p.parent.mkdir(parents=True, exist_ok=True)
    if p.is_symlink() or p.exists():
        p.unlink()
    if mode == "120000":
        os.symlink(data.decode(), p)
    else:
        p.write_bytes(data)
        os.chmod(p, 0o755 if mode == "100755" else 0o644)


def revert_between(cfg, pre, post, label):
    """Put files changed between pre and post back to their pre state.
    Files edited again since post are left alone and reported."""
    safety = snapshot(cfg, f"before undo: {label}")
    reverted, skipped = [], []
    for ch in changed_files(pre, post):
        path = ch["path"]
        _, post_sha = blob_of(post, path)
        if current_blob(path) != post_sha:
            skipped.append(path)
            continue
        write_from(pre, path)
        reverted.append(path)
    after = snapshot(cfg, f"undo: {label}")
    return {"reverted": reverted, "skipped": skipped, "safety": safety, "after": after}


def restore_all(cfg, commit):
    safety = snapshot(cfg, f"before restore to {commit[:10]}")
    for ch in changed_files(safety, commit):
        write_from(commit, ch["path"])
    snapshot(cfg, f"restored to {commit[:10]}")
    return safety


# ---------------------------------------------------------------- system changes
# In system mode each turn also snapshots readable files in /etc and /usr/local
# (into a separate private repo) and the list of explicitly installed packages.

SYS_GIT = STATE_DIR / "system.git"
SYS_ROOTS = ("etc", "usr/local")
SYS_MAX = 1_000_000


def sgit(*args, env=None, **kw):
    e = {"GIT_DIR": str(SYS_GIT), "GIT_WORK_TREE": "/"}
    e.update(env or {})
    return git(*args, env=e, **kw)


def sys_files():
    out = []
    for root in SYS_ROOTS:
        for dirpath, dirs, files in os.walk("/" + root):
            dirs[:] = [d for d in dirs if os.access(os.path.join(dirpath, d), os.R_OK | os.X_OK)]
            for f in files:
                p = os.path.join(dirpath, f)
                try:
                    if os.path.islink(p) or (os.path.isfile(p) and os.access(p, os.R_OK)
                                             and os.path.getsize(p) <= SYS_MAX):
                        out.append(p[1:])
                except OSError:
                    pass
    return sorted(out)


def packages():
    if not shutil.which("pacman"):
        return []
    r = subprocess.run(["pacman", "-Qqe"], capture_output=True, text=True)
    return sorted(r.stdout.split())


def sys_snapshot(message):
    with _snap_lock:
        if not (SYS_GIT / "HEAD").exists():
            subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(SYS_GIT)], check=True)
            sgit("config", "gc.auto", "256")
        with tempfile.TemporaryDirectory() as td:
            idx = {"GIT_INDEX_FILE": str(Path(td) / "index")}
            sgit("read-tree", "--empty", env=idx)
            files = sys_files()
            if files:
                # --ignore-missing: files can vanish between listing and hashing.
                sgit("update-index", "--add", "--ignore-missing", "-z", "--stdin", env=idx,
                     input=("\0".join(files) + "\0").encode(), check=False)
            tree = sgit("write-tree", env=idx).strip()
        head = sgit("rev-parse", "-q", "--verify", "refs/heads/main", check=False).strip()
        if head and sgit("rev-parse", head + "^{tree}").strip() == tree:
            commit = head
        else:
            args = ["commit-tree", tree, "-m", message] + (["-p", head] if head else [])
            commit = sgit(*args).strip()
            sgit("update-ref", "refs/heads/main", commit)
    return {"commit": commit, "packages": packages()}


def sys_changes(pre, post):
    files = []
    if pre["commit"] != post["commit"]:
        for line in sgit("diff", "--name-status", "--no-renames", pre["commit"], post["commit"]).splitlines():
            st, _, path = line.partition("\t")
            files.append({"status": st[:1], "path": "/" + path})
    a, b = set(pre["packages"]), set(post["packages"])
    return {"files": files, "installed": sorted(b - a), "removed": sorted(a - b)}


def sys_undo_script(pre, post, ch, workdir):
    """Shell script (run as root through pkexec) that puts /etc, /usr/local and the
    package list back as they were before the turn. Files changed again since are skipped."""
    lines = ["#!/bin/sh", "set -u", "status=0"]
    q = shlex.quote
    if ch["installed"]:
        lines.append("pacman -Rns --noconfirm " + " ".join(q(p) for p in ch["installed"]) + " || status=1")
    if ch["removed"]:
        lines.append("pacman -S --needed --noconfirm " + " ".join(q(p) for p in ch["removed"]) + " || status=1")
    skipped = []
    for i, f in enumerate(ch["files"]):
        rel = f["path"][1:]
        cur = Path(f["path"])
        post_line = sgit("ls-tree", post["commit"], "--", rel, check=False).strip()
        post_sha = post_line.split()[2] if post_line else None
        try:
            now_sha = (sgit("hash-object", "--stdin", input=os.readlink(cur).encode()).strip()
                       if cur.is_symlink() else
                       sgit("hash-object", "--no-filters", "--", str(cur)).strip() if cur.exists() else None)
        except RuntimeError:
            now_sha = "unreadable"
        if now_sha != post_sha:
            skipped.append(f["path"])
            continue
        pre_line = sgit("ls-tree", pre["commit"], "--", rel, check=False).strip()
        if not pre_line:
            lines.append(f"rm -f -- {q(f['path'])} || status=1")
            continue
        mode, _t, sha = pre_line.split("\t")[0].split()
        data = subprocess.run(["git", "--git-dir", str(SYS_GIT), "cat-file", "blob", sha],
                              capture_output=True, check=True).stdout
        src = Path(workdir) / f"f{i}"
        if mode == "120000":
            lines.append(f"ln -sfn {q(data.decode())} {q(f['path'])} || status=1")
        else:
            src.write_bytes(data)
            lines.append(f"install -D -m {'755' if mode == '100755' else '644'} {q(str(src))} {q(f['path'])} "
                         "|| status=1")
    lines.append("exit $status")
    return "\n".join(lines) + "\n", skipped


def sys_undo(turn):
    ch = turn.get("system") or {}
    if not (ch.get("files") or ch.get("installed") or ch.get("removed")):
        return {"ok": True, "skipped": []}
    with tempfile.TemporaryDirectory() as td:
        os.chmod(td, 0o755)
        script, skipped = sys_undo_script(turn["sys_pre"], turn["sys_post"], ch, td)
        sp = Path(td) / "undo.sh"
        sp.write_text(script)
        os.chmod(sp, 0o755)
        r = subprocess.run(["pkexec", "/bin/sh", str(sp)], capture_output=True, text=True)
    return {"ok": r.returncode == 0, "skipped": skipped,
            "error": (r.stderr or r.stdout).strip()[-800:] if r.returncode else ""}


# ---------------------------------------------------------------- sandbox

def agent_path():
    return os.pathsep.join([str(HOME / ".local/bin"), str(HOME / ".grok/bin"),
                            str(HOME / ".codex/bin"), os.environ.get("PATH") or "/usr/bin"])


def find_bin(name):
    return shutil.which(name, path=agent_path())


def sandbox_argv(cfg, argv):
    if cfg.get("access") != "sandbox":
        return argv
    bw = shutil.which("bwrap")
    if not bw:
        raise RuntimeError("bubblewrap (bwrap) is not installed; refusing to run an agent "
                           "unsandboxed. Install it with: sudo pacman -S bubblewrap")
    a = [bw, "--ro-bind", "/", "/", "--dev-bind", "/dev", "/dev", "--tmpfs", "/tmp",
         "--bind", str(HOME), str(HOME)]
    run = os.environ.get("XDG_RUNTIME_DIR")
    if run and os.path.isdir(run):
        a += ["--bind", run, run]
    for rel in cfg["read_only"]:
        p = HOME / rel
        if p.exists():
            a += ["--ro-bind", str(p), str(p)]
    a += ["--die-with-parent", "--chdir", str(HOME), "--"]
    return a + argv


def sandbox_selftest(cfg):
    if cfg.get("access") != "sandbox":
        agent = shutil.which("pkexec") is not None
        return True, ("System access · root changes need your password · undo anything" if agent
                      else "System access · pkexec missing, so root changes will fail")
    try:
        argv = sandbox_argv(cfg, ["sh", "-c",
                                  "touch /usr/.archpilot-test 2>/dev/null && echo WRITABLE || echo OK"])
        r = subprocess.run(argv, capture_output=True, text=True, timeout=10)
        if r.stdout.strip() == "OK":
            return True, "sandbox active: system files read-only, sudo disabled"
        return False, (r.stderr or r.stdout).strip() or "sandbox did not isolate /usr"
    except Exception as e:
        return False, str(e)


# ---------------------------------------------------------------- output parsing

def short(s, n=160):
    s = " ".join(str(s).split())
    return s if len(s) <= n else s[: n - 1] + "…"


def describe_tool(name, inp):
    name = name or "tool"
    if not isinstance(inp, dict):
        return f"{name} {short(inp)}" if inp else name
    for key in ("command", "cmd"):
        if key in inp:
            c = inp[key]
            return "$ " + short(" ".join(c) if isinstance(c, list) else c)
    for key in ("file_path", "path", "filePath", "target_file", "pattern", "url", "query"):
        if key in inp:
            return f"{name} {short(str(inp[key]).replace(str(HOME), '~'))}"
    return name


class Parser:
    """Turns an agent's stdout lines into chat events: ('text'|'activity', str)."""

    def __init__(self, kind):
        self.kind = kind
        self.session = None
        self.final = None
        self.error = None
        self.texts = []

    def feed(self, line):
        line = line.rstrip("\n")
        if not line.strip():
            return
        try:
            o = json.loads(line)
        except ValueError:
            yield ("text" if self.kind == "text" else "activity", line if self.kind == "text" else short(line, 300))
            return
        if not isinstance(o, dict):
            return
        for k in ("session_id", "sessionId", "thread_id", "chatId", "chat_id", "conversation_id"):
            if isinstance(o.get(k), str) and o[k]:
                self.session = o[k]
        if self.kind == "codex-json":
            yield from self._codex(o)
        else:
            yield from self._stream(o)

    def _stream(self, o):
        t = o.get("type")
        if t == "assistant":
            content = (o.get("message") or {}).get("content") or []
            if isinstance(content, str):
                content = [{"type": "text", "text": content}]
            for b in content:
                if b.get("type") == "text" and b.get("text", "").strip():
                    self.texts.append(b["text"])
                    yield ("text", b["text"])
                elif b.get("type") == "tool_use":
                    yield ("activity", describe_tool(b.get("name"), b.get("input")))
        elif t == "tool_call" and o.get("subtype") == "started":
            tc = o.get("tool_call") or {}
            for name, body in tc.items():
                args = body.get("args") if isinstance(body, dict) else None
                yield ("activity", describe_tool(name.replace("ToolCall", ""), args))
        elif t == "result":
            if o.get("is_error") or (o.get("subtype") not in (None, "success")):
                self.error = o.get("result") or o.get("error") or o.get("subtype")
            elif isinstance(o.get("result"), str):
                self.final = o["result"]
        elif t == "error":
            self.error = o.get("message") or o.get("error") or json.dumps(o)
        elif t in ("text", "message", "assistant_message", "agent_message") or o.get("role") == "assistant":
            txt = o.get("text") if isinstance(o.get("text"), str) else o.get("content")
            if isinstance(txt, str) and txt.strip():
                self.texts.append(txt)
                yield ("text", txt)

    def _codex(self, o):
        t = o.get("type", "")
        item = o.get("item") or {}
        it = item.get("type")
        if t == "item.completed" and it in ("agent_message", "assistant_message"):
            txt = item.get("text") or ""
            if txt.strip():
                self.texts.append(txt)
                yield ("text", txt)
        elif t == "item.started" and it == "command_execution":
            yield ("activity", "$ " + short(item.get("command", "")))
        elif t == "item.completed" and it == "file_change":
            for c in item.get("changes") or []:
                yield ("activity", f"{c.get('kind', 'edit')} {str(c.get('path', '')).replace(str(HOME), '~')}")
        elif t == "item.completed" and it == "web_search":
            yield ("activity", "search " + short(item.get("query", "")))
        elif t in ("turn.failed", "error"):
            err = o.get("error") or {}
            self.error = (err.get("message") if isinstance(err, dict) else err) or o.get("message")


# ---------------------------------------------------------------- conversations & turns

class Store:
    # While a turn streams, a chat is written to disk at most this often (seconds); the
    # in-memory copy, which clients read, is always current.
    FLUSH_EVERY = 0.5

    def __init__(self):
        self.lock = threading.RLock()
        # Notified on every change, so clients can long-poll instead of polling.
        self.changed = threading.Condition(self.lock)
        self.version = 0
        self.flushed = {}
        self.convs = {}
        for f in sorted(CONV_DIR.glob("*.json")):
            try:
                c = json.loads(f.read_text())
                self.convs[c["id"]] = c
            except Exception:
                pass
        for c in self.convs.values():  # a crash mid-turn leaves "running"
            for m in c["messages"]:
                if m.get("status") in ("running", "queued"):
                    m["status"] = "failed"
                    m.setdefault("error", "archpilot was restarted during this turn")

    def save(self, conv, flush=True):
        with self.lock:
            now = time.time()
            conv["updated"] = now
            conv["rev"] = conv.get("rev", 0) + 1
            self.version += 1
            if flush or now - self.flushed.get(conv["id"], 0) >= self.FLUSH_EVERY:
                self.flushed[conv["id"]] = now
                write_json(CONV_DIR / f"{conv['id']}.json", conv)
            self.changed.notify_all()

    def wait(self, pred, timeout):
        """Block until pred() is true or `timeout` seconds pass (long-poll)."""
        with self.changed:
            self.changed.wait_for(pred, timeout=max(0.0, min(timeout, 30.0)))

    def new(self, agent):
        with self.lock:
            cid = uuid.uuid4().hex[:12]
            conv = {"id": cid, "agent": agent, "title": "New chat", "session": None,
                    "created": time.time(), "messages": []}
            self.convs[cid] = conv
            self.save(conv)
            return conv

    def summary(self):
        with self.lock:
            out = [{"id": c["id"], "agent": c["agent"], "title": c["title"],
                    "updated": c.get("updated", 0),
                    "busy": any(m.get("status") in ("running", "queued") for m in c["messages"])}
                   for c in self.convs.values() if not c.get("deleted")]
        return sorted(out, key=lambda c: -c["updated"])


class Runner:
    """Runs one turn at a time so every turn's snapshot/undo is exact."""

    def __init__(self, cfg, store):
        self.cfg = cfg
        self.store = store
        self.queue = []
        self.cv = threading.Condition()
        self.proc = None
        self.current = None
        self.stop_requested = set()
        threading.Thread(target=self._loop, daemon=True).start()

    def submit(self, conv, text):
        with self.store.lock:
            tid = uuid.uuid4().hex[:12]
            conv["messages"].append({"role": "user", "text": text, "ts": time.time()})
            turn = {"role": "assistant", "turn": tid, "agent": conv["agent"], "status": "queued",
                    "parts": [], "ts": time.time(), "changes": [], "checks": []}
            conv["messages"].append(turn)
            if conv["title"] == "New chat":
                conv["title"] = short(text, 60)
            self.store.save(conv)
        with self.cv:
            self.queue.append((conv["id"], tid))
            self.cv.notify()
        return tid

    def stop(self, tid):
        with self.cv:
            self.stop_requested.add(tid)
            self.queue = [q for q in self.queue if q[1] != tid]
            if self.current == tid and self.proc and self.proc.poll() is None:
                proc = self.proc

                def kill(sig):
                    try:
                        if proc.poll() is None:
                            os.killpg(proc.pid, sig)
                    except ProcessLookupError:
                        pass
                kill(signal.SIGTERM)
                threading.Timer(3, kill, (signal.SIGKILL,)).start()
        conv, turn = self.find(tid)
        if turn and turn["status"] == "queued":
            with self.store.lock:
                turn["status"] = "stopped"
                self.store.save(conv)

    def find(self, tid):
        with self.store.lock:
            for c in self.store.convs.values():
                for m in c["messages"]:
                    if m.get("turn") == tid:
                        return c, m
        return None, None

    def _loop(self):
        while True:
            with self.cv:
                while not self.queue:
                    self.cv.wait()
                cid, tid = self.queue.pop(0)
                self.current = tid
            try:
                self._run(cid, tid)
            except Exception as e:
                conv, turn = self.find(tid)
                if turn:
                    with self.store.lock:
                        turn["status"] = "failed"
                        turn["error"] = f"{type(e).__name__}: {e}"
                        self.store.save(conv)
            finally:
                with self.cv:
                    self.current = None
                    self.proc = None

    def _part(self, conv, turn, kind, text):
        with self.store.lock:
            parts = turn["parts"]
            if kind == "activity" and parts and parts[-1]["kind"] == "activity" \
                    and parts[-1]["text"] == text:
                return
            parts.append({"kind": kind, "text": text})
            self.store.save(conv, flush=False)

    def _build_prompt(self, conv):
        user_msgs = [m for m in conv["messages"] if m["role"] == "user"]
        prompt = user_msgs[-1]["text"]
        if conv.get("session"):
            return prompt, True
        prompt = build_preamble(self.cfg) + prompt
        if len(user_msgs) > 1:  # no session id to resume: replay the chat as context
            hist = []
            for m in conv["messages"][:-2]:
                if m["role"] == "user":
                    hist.append("User: " + m["text"])
                elif m["role"] == "assistant":
                    txt = "\n".join(p["text"] for p in m.get("parts", []) if p["kind"] == "text")
                    if txt:
                        hist.append("You: " + txt)
            prompt += "\n\n(Earlier in this chat)\n" + "\n\n".join(hist[-12:])
        return prompt, False

    def _run(self, cid, tid):
        cfg = self.cfg
        conv = self.store.convs[cid]
        turn = next(m for m in conv["messages"] if m.get("turn") == tid)
        if tid in self.stop_requested:
            return
        agent = cfg["agents"].get(conv["agent"])
        if not agent:
            raise RuntimeError(f"unknown agent {conv['agent']}")
        binpath = find_bin(agent["bin"])
        if not binpath:
            raise RuntimeError(f"`{agent['bin']}` is not installed (looked in ~/.local/bin, "
                               f"~/.grok/bin and PATH)")
        prompt, resuming = self._build_prompt(conv)
        template = agent["resume"] if resuming else agent["new"]
        argv = [binpath] + [a.replace("{prompt}", prompt).replace("{session}", conv.get("session") or "")
                            for a in template]
        argv = sandbox_argv(cfg, argv)
        request = [m for m in conv["messages"] if m["role"] == "user"][-1]["text"]

        with self.store.lock:
            turn["status"] = "running"
            turn["started"] = time.time()
            self.store.save(conv)
        pre = snapshot(cfg, f"before {conv['agent']} turn {tid}")
        turn["pre"] = pre
        system_mode = cfg.get("access") != "sandbox"
        sys_pre = sys_snapshot(f"before turn {tid}") if system_mode else None

        env = dict(os.environ)
        env.update(agent.get("env") or {})
        env["PATH"] = agent_path()
        env["ARCHPILOT"] = "1"
        parser = Parser(agent.get("parser", "text"))
        stderr_lines = []
        with self.cv:
            if tid in self.stop_requested:
                return
            self.proc = proc = subprocess.Popen(
                argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                text=True, bufsize=1, env=env, cwd=str(HOME), start_new_session=True)

        def drain_err():
            for line in proc.stderr:
                stderr_lines.append(line)
                del stderr_lines[:-60]
        errt = threading.Thread(target=drain_err, daemon=True)
        errt.start()

        for line in proc.stdout:
            for kind, text in parser.feed(line):
                self._part(conv, turn, kind, text)
        code = proc.wait()
        errt.join(timeout=2)

        if parser.session:
            conv["session"] = parser.session
        if parser.final and not parser.texts:
            self._part(conv, turn, "text", parser.final)

        post = snapshot(cfg, f"after {conv['agent']} turn {tid}: {short(request, 70)}")
        changes = changed_files(pre, post)
        checks = run_checks(changes)
        sysch = None
        if system_mode:
            sys_post = sys_snapshot(f"after turn {tid}: {short(request, 70)}")
            sysch = sys_changes(sys_pre, sys_post)
        with self.store.lock:
            turn["post"] = post
            turn["changes"] = changes
            if sysch and (sysch["files"] or sysch["installed"] or sysch["removed"]):
                turn["system"] = sysch
                turn["sys_pre"], turn["sys_post"] = sys_pre, sys_post
            turn["checks"] = checks
            turn["finished"] = time.time()
            if tid in self.stop_requested:
                turn["status"] = "stopped"
            elif code != 0 or parser.error:
                turn["status"] = "failed"
                err = parser.error or "".join(stderr_lines[-15:]).strip() or f"exit code {code}"
                err = err if isinstance(err, str) else json.dumps(err)
                turn["error"] = err[-1500:]
                if any(w in err.lower() for w in ("log in", "login", "auth", "api key", "unauthor")):
                    turn["error"] += "\n\nThis looks like a sign-in problem: use “Sign in” next to the assistant in the sidebar."
            else:
                turn["status"] = "done"
            self.store.save(conv)
        write_json(TURN_DIR / f"{tid}.json", {
            "turn": tid, "conv": cid, "agent": conv["agent"], "prompt": request,
            "pre": pre, "post": post, "changes": changes, "status": turn["status"],
            "ts": turn["ts"], "system": turn.get("system"),
            "sys_pre": turn.get("sys_pre"), "sys_post": turn.get("sys_post")})
        n = len(changes) + len((sysch or {}).get("files", []))
        pk = len((sysch or {}).get("installed", [])) + len((sysch or {}).get("removed", []))
        if n or pk:
            what = ", ".join(x for x in (f"{n} file(s)" if n else "", f"{pk} package(s)" if pk else "") if x)
            notify(f"{agent.get('label', conv['agent'])} changed {what}", "Open archpilot to review or undo.")


def run_checks(changes):
    """Validate configs touched by a turn. Returns a list of {name, ok, output}."""
    out = []
    if any(c["path"].startswith(".config/hypr/") for c in changes) and shutil.which("hyprctl") \
            and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        try:
            subprocess.run(["hyprctl", "reload"], capture_output=True, timeout=10)
            time.sleep(0.8)
            r = subprocess.run(["hyprctl", "configerrors"], capture_output=True, text=True, timeout=10)
            txt = r.stdout.strip()
            ok = r.returncode == 0 and (not txt or txt.lower() in ("no errors", "ok"))
            out.append({"name": "Hyprland config", "ok": ok, "output": txt or "no errors"})
        except Exception as e:
            out.append({"name": "Hyprland config", "ok": False, "output": str(e)})
    bad, seen = [], False
    for c in changes:
        if c["path"].endswith(".json") and (HOME / c["path"]).is_file():
            seen = True
            try:
                json.loads((HOME / c["path"]).read_text())
            except Exception as e:
                bad.append(f"~/{c['path']}: {e}")
    if seen:
        out.append({"name": "JSON files", "ok": not bad, "output": "\n".join(bad) or "valid"})
    return out


def notify(title, body):
    if shutil.which("notify-send"):
        subprocess.Popen(["notify-send", "-a", "archpilot", title, body],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


# ---------------------------------------------------------------- HTTP server

class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def make_handler(cfg, store, runner, token):
    port = cfg["port"]
    allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
    sandbox_ok, sandbox_msg = sandbox_selftest(cfg)
    status = {"ok": sandbox_ok, "msg": sandbox_msg}

    def app_state():
        agents = {k: {"label": a.get("label", k), "installed": bool(find_bin(a["bin"]))}
                  for k, a in cfg["agents"].items()}
        return {"agents": agents, "conversations": store.summary(), "sandbox": status,
                "access": cfg.get("access", "system"), "queue": len(runner.queue),
                "current": runner.current, "version": store.version}

    def wait_secs(q):
        try:
            return float(q.get("wait", ["0"])[0])
        except ValueError:
            return 0.0

    class H(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def _send(self, code, body, ctype="application/json", headers=()):
            data = body if isinstance(body, bytes) else (
                body.encode() if isinstance(body, str) else json.dumps(body).encode())
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            if not any(k == "Cache-Control" for k, _ in headers):
                self.send_header("Cache-Control", "no-store")
            self.send_header("X-Frame-Options", "DENY")
            for k, v in headers:
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(data)

        def _asset(self, name):
            # Built files only: flat, hashed names (index-ab12.js), never a path.
            if not name or "/" in name or name.startswith(".") or "\\" in name:
                return self._send(404, {"error": "not found"})
            f = UI_DIR / "assets" / name
            ctype = ASSET_TYPES.get(f.suffix)
            if not ctype or not f.is_file():
                return self._send(404, {"error": "not found"})
            # The name changes with the content, so a cached copy never goes stale.
            return self._send(200, f.read_bytes(), ctype,
                              [("Cache-Control", "private, max-age=31536000, immutable")])

        def _authed(self):
            # Host check blocks DNS rebinding; the cookie is only set via the
            # token URL; the custom header blocks cross-site form posts.
            if self.headers.get("Host") not in allowed_hosts:
                return False
            cookie = self.headers.get("Cookie", "")
            ok = any(c.strip() == f"archpilot={token}" for c in cookie.split(";"))
            if self.command == "POST":
                ok = ok and self.headers.get("X-Archpilot") == "1"
            return ok

        def do_GET(self):
            u = urllib.parse.urlparse(self.path)
            q = urllib.parse.parse_qs(u.query)
            if u.path == "/ping":
                return self._send(200, {"ok": True})
            if u.path == "/" and secrets.compare_digest(q.get("t", [""])[0], token) \
                    and self.headers.get("Host") in allowed_hosts:
                go = q.get("c", [""])[0]
                return self._send(303, b"", "text/plain", [
                    ("Location", f"/?c={go}#{go}" if go.isalnum() else "/"),
                    ("Set-Cookie", f"archpilot={token}; HttpOnly; SameSite=Strict; Path=/")])
            if not self._authed():
                return self._send(403, "Open archpilot with the `archpilot` command.", "text/plain")
            if u.path.startswith("/assets/"):
                return self._asset(u.path[len("/assets/"):])
            if u.path == "/":
                # Embed the first state so the page renders complete, with no loading flash.
                boot = {"state": app_state(), "theme": current_theme()}
                cid = q.get("c", [""])[0]
                if cid in store.convs and not store.convs[cid].get("deleted"):
                    with store.lock:
                        boot["conv"] = json.loads(json.dumps(store.convs[cid]))
                js = "window.BOOT = " + json.dumps(boot).replace("</", "<\\/") + ";"
                try:
                    page = (UI_DIR / "index.html").read_text()
                except OSError:
                    return self._send(500, f"archpilot's app is missing ({UI_DIR}). Reinstall archpilot, "
                                      "or run `archpilot tui`.", "text/plain")
                html = page.replace("/*BOOT*/", js, 1)
                return self._send(200, html.encode(), "text/html; charset=utf-8", [("Content-Security-Policy", CSP)])
            if u.path == "/api/state":
                # ?v=N&wait=S: answer once the store moves past version N (or after S s).
                if "v" in q:
                    try:
                        v = int(q["v"][0])
                    except ValueError:
                        v = -1
                    store.wait(lambda: store.version != v, wait_secs(q))
                return self._send(200, app_state())
            if u.path == "/api/theme":
                return self._send(200, current_theme())
            if u.path.startswith("/api/conv/"):
                c = store.convs.get(u.path.split("/")[3])
                if not c:
                    return self._send(404, {"error": "no such chat"})
                try:
                    since = int(q.get("rev", ["-1"])[0])
                except ValueError:
                    since = -1
                # ?wait=S: hold the request until the chat changes (or S seconds pass).
                store.wait(lambda: c.get("rev", 0) != since or c.get("deleted"), wait_secs(q))
                with store.lock:
                    if c.get("rev", 0) == since:
                        return self._send(200, {"unchanged": True})
                    return self._send(200, c)
            if u.path.startswith("/api/diff/"):
                _, t = runner.find(u.path.split("/")[3])
                if not t or not t.get("post"):
                    return self._send(404, {"error": "no changes recorded"})
                diff = git("diff", "--no-renames", "--src-prefix=a/~/", "--dst-prefix=b/~/",
                           "-p", t["pre"], t["post"])
                sc = t.get("system")
                if sc:
                    if sc["files"]:
                        diff += sgit("diff", "--no-renames", "--src-prefix=a/", "--dst-prefix=b/", "-p",
                                     t["sys_pre"]["commit"], t["sys_post"]["commit"], check=False)
                    for pkg in sc["installed"]:
                        diff += f"diff --git package {pkg}\n+ installed {pkg}\n"
                    for pkg in sc["removed"]:
                        diff += f"diff --git package {pkg}\n- removed {pkg}\n"
                return self._send(200, {"diff": diff})
            return self._send(404, {"error": "not found"})

        def do_POST(self):
            if not self._authed():
                return self._send(403, {"error": "forbidden"})
            n = int(self.headers.get("Content-Length") or 0)
            try:
                body = json.loads(self.rfile.read(n) or b"{}")
            except ValueError:
                return self._send(400, {"error": "bad json"})
            p = urllib.parse.urlparse(self.path).path
            if p == "/api/new":
                if body.get("agent") not in cfg["agents"]:
                    return self._send(400, {"error": "unknown agent"})
                return self._send(200, store.new(body["agent"]))
            if p == "/api/send":
                c = store.convs.get(body.get("conv"))
                text = (body.get("text") or "").strip()
                if not c or not text:
                    return self._send(400, {"error": "missing chat or text"})
                if any(m.get("status") in ("running", "queued") for m in c["messages"]):
                    return self._send(409, {"error": "this chat is still working"})
                return self._send(200, {"turn": runner.submit(c, text)})
            if p == "/api/stop":
                runner.stop(body.get("turn"))
                return self._send(200, {"ok": True})
            if p == "/api/undo":
                conv, t = runner.find(body.get("turn"))
                if not t or not (t.get("changes") or t.get("system")):
                    return self._send(400, {"error": "nothing to undo"})
                if t.get("undone"):
                    return self._send(400, {"error": "already undone"})
                with runner.cv:  # don't undo while another turn is editing files
                    if runner.current or runner.queue:
                        return self._send(409, {"error": "wait for running chats to finish first"})
                    res = revert_between(cfg, t["pre"], t["post"], f"turn {t['turn']}")
                    sres = sys_undo(t) if t.get("system") else None
                checks = run_checks(t["changes"])
                with store.lock:
                    t["undone"] = {"ts": time.time(), **res}
                    note = f"Undid {len(res['reverted'])} file(s)."
                    if sres is not None:
                        if sres["ok"]:
                            sc = t["system"]
                            note += (f" System: restored {len(sc['files']) - len(sres['skipped'])} file(s)"
                                     f"{', removed ' + ', '.join(sc['installed']) if sc['installed'] else ''}"
                                     f"{', reinstalled ' + ', '.join(sc['removed']) if sc['removed'] else ''}.")
                            if sres["skipped"]:
                                note += " Left alone (changed again since): " + ", ".join(sres["skipped"])
                        else:
                            note += (" System changes were not undone (password dialog cancelled or failed"
                                     f"{': ' + sres['error'] if sres['error'] else ''}).")
                    if res["skipped"]:
                        note += (f" Left {len(res['skipped'])} alone because they were edited again "
                                 "since: " + ", ".join("~/" + s for s in res["skipped"]))
                    note += "".join(f"\n{c['name']}: {'OK' if c['ok'] else c['output']}" for c in checks)
                    conv["messages"].append({"role": "system", "ts": time.time(), "text": note})
                    store.save(conv)
                return self._send(200, res)
            if p == "/api/access":
                mode = body.get("access")
                if mode not in ("system", "sandbox"):
                    return self._send(400, {"error": "access must be system or sandbox"})
                with runner.cv:
                    if runner.current or runner.queue:
                        return self._send(409, {"error": "wait for running chats to finish first"})
                    cfg["access"] = mode
                    save_user_setting("access", mode)
                    ok, msg = sandbox_selftest(cfg)
                    status.update(ok=ok, msg=msg)
                return self._send(200, {"access": mode, "sandbox": status})
            if p == "/api/rename":
                c = store.convs.get(body.get("conv"))
                if c:
                    with store.lock:
                        if body.get("delete"):
                            c["deleted"] = True
                        if body.get("title"):
                            c["title"] = short(body["title"], 80)
                        store.save(c)
                return self._send(200, {"ok": True})
            if p == "/api/login":
                a = cfg["agents"].get(body.get("agent"))
                if not a:
                    return self._send(400, {"error": "unknown agent"})
                b = find_bin(a["bin"])
                if not b:
                    return self._send(400, {"error": f"{a['bin']} is not installed"})
                cmd = shlex.join([b] + list(a.get("login", [a["bin"]])[1:]))
                term = cfg.get("terminal", "ghostty")
                try:
                    subprocess.Popen([term, "-e", "bash", "-lc",
                                      f"{cmd}; echo; read -rp 'Done. Press Enter to close.'"],
                                     start_new_session=True, stdout=subprocess.DEVNULL,
                                     stderr=subprocess.DEVNULL)
                except FileNotFoundError:
                    return self._send(400, {"error": f"terminal {term} not found"})
                return self._send(200, {"ok": True})
            return self._send(404, {"error": "not found"})

    return H


def serve():
    ensure_dirs()
    cfg = load_config()
    store = Store()
    runner = Runner(cfg, store)
    # A restart after an update keeps the token, so open windows keep working.
    token = os.environ.pop("ARCHPILOT_TOKEN", "") or secrets.token_urlsafe(24)
    httpd = Server(("127.0.0.1", cfg["port"]), make_handler(cfg, store, runner, token))
    threading.Thread(target=restart_when_updated, args=(runner, token), daemon=True).start()
    tf = STATE_DIR / "token"
    fd = os.open(tf, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    os.write(fd, token.encode())
    os.close(fd)
    (STATE_DIR / "server.pid").write_text(str(os.getpid()))
    snapshot(cfg, "archpilot started")
    print(f"archpilot listening on http://127.0.0.1:{cfg['port']}/", flush=True)
    httpd.serve_forever()


def restart_when_updated(runner, token):
    """An update (archy47-update, install.sh) replaces archpilot's files while the server
    runs, maybe even during the turn that ran the update. Once no turn is running,
    re-exec into the new code with the same token."""
    def stamp():
        try:
            return tuple((APP_DIR / f).stat().st_mtime for f in ("archpilot.py", "ui/index.html"))
        except OSError:
            return None
    start = stamp()
    while True:
        time.sleep(5)
        now = stamp()
        if not now or now == start:
            continue
        with runner.cv:
            if runner.current or runner.queue:
                continue
            time.sleep(1)  # let the installer finish copying
            os.execve(sys.executable, [sys.executable, str(APP_DIR / "archpilot.py"), "serve"],
                      {**os.environ, "ARCHPILOT_TOKEN": token})


def server_up(port):
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/ping", timeout=1) as r:
            return r.status == 200
    except Exception:
        return False


def ensure_server(port):
    if not server_up(port):
        log = open(STATE_DIR / "server.log", "ab")
        subprocess.Popen([sys.executable, str(Path(__file__).resolve()), "serve"],
                         stdout=log, stderr=log, stdin=subprocess.DEVNULL, start_new_session=True)
        for _ in range(80):
            if server_up(port):
                break
            time.sleep(0.1)
        else:
            sys.exit(f"archpilot: server did not start, see {STATE_DIR / 'server.log'}")


def open_ui():
    ensure_dirs()
    cfg = load_config()
    port = cfg["port"]
    ensure_server(port)
    how = cfg.get("open_with", "tui")
    if how == "tui":
        if hyprland():
            hide_agent_surface()
            addr = archpilot_window(port)
            if addr:
                hypr_dispatch(f'hl.dsp.focus({{ window = "address:{addr}" }})')
                return
        term = cfg.get("terminal", "ghostty")
        me = str(Path(__file__).resolve())
        if Path(term).name == "ghostty":
            argv = [term, "--class=archy47.archpilot", "--title=archpilot", "--gtk-single-instance=false",
                    "-e", sys.executable, me, "tui"]
        else:
            argv = [term, "-e", sys.executable, me, "tui"]
        subprocess.Popen(argv, start_new_session=True, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL)
        return
    url = f"http://127.0.0.1:{port}/?t={(STATE_DIR / 'token').read_text().strip()}"
    chrome = next((b for b in ("google-chrome-stable", "chromium") if shutil.which(b)), None)
    if how == "app" and (chrome or shutil.which("firefox")):
        if hyprland():
            # The agent surface (Super + A) covers the desktop, and only agents belong on it:
            # a window opened under it would stay hidden. Put it away first.
            hide_agent_surface()
            # Already open? Focus it instead of starting a second instance.
            addr = archpilot_window(port)
            if addr:
                hypr_dispatch(f'hl.dsp.focus({{ window = "address:{addr}" }})')
                return
        if chrome:
            # Chrome's app mode: a plain window with no tabs or address bar, its own profile.
            argv = [chrome, f"--app={url}", "--class=archpilot", "--ozone-platform-hint=auto",
                    f"--user-data-dir={CONF_DIR / 'chrome-profile'}", "--no-first-run",
                    "--no-default-browser-check"]
        else:
            argv = ["firefox", "--new-instance", "--profile", str(firefox_profile()),
                    "--name", "archpilot", url]
        subprocess.Popen(argv, start_new_session=True, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL)
    elif "{url}" in how:
        subprocess.Popen(["bash", "-c", how.replace("{url}", url)], start_new_session=True)
    else:
        subprocess.Popen(["xdg-open", url], start_new_session=True)


def hyprland():
    return bool(shutil.which("hyprctl") and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"))


def hypr_dispatch(lua):
    """Run a dispatcher. Archy47's Hyprland takes Lua (hl.dsp...), not the old
    `dispatch focuswindow class:x` form."""
    subprocess.run(["hyprctl", "dispatch", lua], capture_output=True, timeout=5)


def hypr_json(what):
    r = subprocess.run(["hyprctl", what, "-j"], capture_output=True, text=True, timeout=5)
    try:
        return json.loads(r.stdout or "null")
    except ValueError:
        return None


def archpilot_window(port):
    """Address of an open archpilot window, or None. On Wayland Chrome ignores --class and
    names an app window after its URL (chrome-127.0.0.1__-Default), so match that and the
    page title; Firefox keeps --name ("archpilot"); the terminal app is archy47.archpilot."""
    for c in hypr_json("clients") or []:
        cls = c.get("class") or c.get("initialClass") or ""
        # Ghostty needs a dotted GTK app id, so the terminal window is archy47.archpilot.
        if cls in ("archpilot", "archy47.archpilot") or (
                cls.startswith("chrome-127.0.0.1") and c.get("title") == "archpilot"):
            return c.get("address")
    return None


def hide_agent_surface():
    for m in hypr_json("monitors") or []:
        if (m.get("specialWorkspace") or {}).get("name") == "special:agent":
            hypr_dispatch('hl.dsp.workspace.toggle_special("agent")')
            return


def firefox_profile():
    prof = CONF_DIR / "ff-profile"
    (prof / "chrome").mkdir(parents=True, exist_ok=True)
    (prof / "user.js").write_text("\n".join(f'user_pref("{k}", {json.dumps(v)});' for k, v in {
        "toolkit.legacyUserProfileCustomizations.stylesheets": True,
        "browser.aboutwelcome.enabled": False,
        "browser.startup.homepage_override.mstone": "ignore",
        "browser.shell.checkDefaultBrowser": False,
        "datareporting.policy.dataSubmissionEnabled": False,
        "datareporting.policy.firstRunURL": "",
        "toolkit.telemetry.reportingpolicy.firstRun": False,
        "browser.tabs.warnOnClose": False,
        "browser.sessionstore.resume_from_crash": False,
        "browser.translations.automaticallyPopup": False,
    }.items()) + "\n")
    (prof / "chrome" / "userChrome.css").write_text(
        "#TabsToolbar, #nav-bar, #PersonalToolbar, #titlebar, #sidebar-main "
        "{ visibility: collapse !important; }\n")
    return prof


# ---------------------------------------------------------------- CLI

def load_turns():
    turns = []
    for f in TURN_DIR.glob("*.json"):
        try:
            turns.append(json.loads(f.read_text()))
        except Exception:
            pass
    return sorted(turns, key=lambda t: t["ts"])


def cli():
    args = sys.argv[1:]
    cmd = args[0] if args else "open"
    if cmd in ("-h", "--help", "help"):
        print(__doc__.strip())
        return
    if cmd == "serve":
        return serve()
    if cmd == "open":
        return open_ui()
    if cmd == "tui":
        ensure_dirs()
        port = load_config()["port"]
        ensure_server(port)
        sys.path.insert(0, str(APP_DIR))
        import tui
        return tui.run(port, theme=current_theme, theme_file=DMS_COLORS)
    ensure_dirs()
    cfg = load_config()
    if cmd == "stop":
        pf = STATE_DIR / "server.pid"
        if pf.exists():
            try:
                os.kill(int(pf.read_text()), signal.SIGTERM)
                print("archpilot server stopped")
            except (ProcessLookupError, ValueError):
                print("archpilot server was not running")
            pf.unlink(missing_ok=True)
        return
    if cmd == "history":
        for t in load_turns()[-30:]:
            when = time.strftime("%m-%d %H:%M", time.localtime(t["ts"]))
            print(f"{t['turn']}  {when}  {t['agent']:<7} {t['status']:<8} "
                  f"{len(t['changes'])} file(s)"
                  f"{'' if not t.get('system') else ' +system'}  {short(t['prompt'], 60)}")
            for c in t["changes"][:8]:
                print(f"      {c['status']} ~/{c['path']}")
        return
    if cmd == "diff" and len(args) > 1:
        t = json.loads((TURN_DIR / f"{args[1]}.json").read_text())
        sys.stdout.write(git("diff", "--no-renames", "--stat", "-p", t["pre"], t["post"]))
        return
    if cmd == "undo":
        turns = [t for t in load_turns() if t["changes"] or t.get("system")]
        if len(args) > 1:
            turns = [t for t in turns if t["turn"] == args[1]]
        if not turns:
            sys.exit("archpilot: no turn with changes found")
        t = turns[-1]
        print(f"Undoing turn {t['turn']} ({t['agent']}): {short(t['prompt'], 70)}")
        res = revert_between(cfg, t["pre"], t["post"], f"turn {t['turn']} (cli)")
        for p in res["reverted"]:
            print(f"  reverted ~/{p}")
        for p in res["skipped"]:
            print(f"  skipped  ~/{p} (edited again since; `archpilot restore {t['pre'][:10]}` "
                  "puts everything back to before that turn)")
        if t.get("system"):
            sc = t["system"]
            print(f"  system: {len(sc['files'])} file(s), installed {sc['installed'] or 'nothing'}, "
                  f"removed {sc['removed'] or 'nothing'}; asking for your password")
            sres = sys_undo(t)
            print("  system changes undone" if sres["ok"] else f"  system undo failed: {sres['error']}")
            for p in sres["skipped"]:
                print(f"  skipped  {p} (edited again since)")
        print(f"To redo the dotfile part: archpilot restore {res['safety'][:10]}")
        return
    if cmd == "snapshots":
        snap_init()
        print(git("log", "--format=%h  %cd  %s", "--date=format:%m-%d %H:%M", "-n", "40",
                  "main", check=False), end="")
        return
    if cmd == "restore" and len(args) > 1:
        commit = git("rev-parse", args[1] + "^{commit}").strip()
        safety = restore_all(cfg, commit)
        print(f"Restored tracked files to {commit[:10]}. To go back: archpilot restore {safety[:10]}")
        return
    print(__doc__.strip())
    sys.exit(2)


if __name__ == "__main__":
    cli()
