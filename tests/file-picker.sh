#!/usr/bin/env bash
# Archelon's file picker from outside the shell: archelon-file-picker against a stand-in
# shell, the portal backend's reading of an app's request, and a plugin's
# archelon.pick_file. Nothing outside a temp folder is touched.
# Run: tests/file-picker.sh
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export XDG_RUNTIME_DIR=$TMP/run HOME=$TMP/home ARCHELON_PLUGIN_HOME=$TMP/home
unset DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
mkdir -p "$XDG_RUNTIME_DIR" "$HOME" "$TMP/bin"
picker=$root/system/usr/local/bin/archelon-file-picker
fails=0; count=0
expect() {
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "  ok    $1"; else fails=$((fails + 1)); printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; fi
}

# A stand-in shell: keeps the request and answers with $ANSWER (JSON paths), as the shell would.
cat > "$TMP/bin/archelon-shell" <<SHELL
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
assert a[:3] == ["ipc", "call", "filepicker"], a
if os.environ.get("NO_SHELL"):
    sys.exit(1)
if a[3] == "open":
    r = json.loads(a[4])
    json.dump(r, open("$TMP/request.json", "w"))
    with open(r["reply"] + ".part", "w") as f:
        json.dump({"paths": json.loads(os.environ.get("ANSWER", "[]"))}, f)
    os.rename(r["reply"] + ".part", r["reply"])
    print("OK")
elif a[3] == "isOpen":
    print("no")
else:
    print("OK")
SHELL
chmod +x "$TMP/bin/archelon-shell"
export PATH=$TMP/bin:$PATH
asked() { python3 -c "import json,sys; r=json.load(open('$TMP/request.json')); print(*[r[k] for k in sys.argv[1:]], sep='|')" "$@"; }

echo "== archelon-file-picker"
out=$(ANSWER='["/a/one.png", "/a/two words.png"]' "$picker" --images --multiple --title "Pick" --path /a); code=$?
expect "prints each path" "$out" $'/a/one.png\n/a/two words.png'
expect "chosen: exit 0" "$code" 0
expect "asks for pictures, several, there" "$(asked mode multiple title path)" "open|True|Pick|/a"
expect "pictures are globs" "$(python3 -c "import json; print(json.load(open('$TMP/request.json'))['filters'][:2])")" "['*.png', '*.jpg']"
"$picker" --save --name notes.txt >/dev/null; expect "cancelled: exit 1" "$?" 1
expect "save, with a name" "$(asked mode name)" "save|notes.txt"
"$picker" --folder --filter '*.x' >/dev/null; expect "folder" "$(asked mode)" "folder"
NO_SHELL=1 "$picker" >/dev/null 2>&1; expect "no shell: exit 2" "$?" 2
expect "nothing left behind" "$(find "$XDG_RUNTIME_DIR/archelon-file-picker" -type f | wc -l)" 0

echo "== the portal's filters"
if python3 -c "import jeepney" 2>/dev/null; then
  got=$(python3 - "$root/system/usr/local/lib/archelon/portal-filechooser" <<'PY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("pf", sys.argv[1])
pf = importlib.util.module_from_spec(importlib.util.spec_from_loader("pf", loader))
loader.exec_module(pf)
f = lambda *filters: {"filters": ("a(sa(us))", list(filters))}
print(pf.globs_of(f(("Images", [(0, "*.[pP][nN][gG]"), (0, "*.jpg")]))))
print(pf.globs_of(f(("Images", [(0, "*.png")]), ("All", [(0, "*")]))))
print("*.png" in pf.globs_of(f(("PNG", [(1, "image/png")]))), pf.globs_of(f(("?", [(1, "x-made/up")]))), pf.globs_of({}))
print(pf.text(b"/home/k/My Files\0"), pf.unbracket("*.[tT]xt"), pf.unbracket("*.[ab]c"))
PY
)
  expect "any-case brackets undone; anything-goes wins; types become globs" "$got" \
"['*.jpg', '*.png']
[]
True [] []
/home/k/My Files *.txt *.[ab]c"
else
  echo "  skip  (python-jeepney not installed)"
fi

echo "== a plugin's archelon.pick_file"
if command -v lua >/dev/null; then
  d=$HOME/.config/archelon/plugins/pick; mkdir -p "$d"
  cat > "$d/plugin.toml" <<'TOML'
id = "pick"
name = "Pick"
version = "1.0.0"
description = "Asks for a file."
permissions = ["pick-file"]

[[beacon]]
title = "Pick a picture"
action = "choose"

[[beacon]]
title = "Picked"
action = "chosen"
TOML
  cat > "$d/main.lua" <<'LUA'
function choose(ctx) archelon.pick_file("chosen", { images = true, title = "A picture", filters = { "*.xcf" } }) end
function chosen(ctx) archelon.data.write("got", table.concat(ctx.args, ",")) end
LUA
  printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$root/system/usr/local/bin/archelon-plugin" > "$TMP/bin/archelon-plugin"
  chmod +x "$TMP/bin/archelon-plugin"          # what the plugin tool calls itself as
  plugin=(archelon-plugin)
  export ARCHELON_PLUGIN_RUNTIME=$root/system/usr/local/lib/archelon/plugin-runtime.lua ARCHELON_FILE_PICKER=$picker
  data=$HOME/.local/share/archelon-plugins/data/pick
  expect "valid with the pick-file permission" "$("${plugin[@]}" check "$d" 2>&1 | grep -c valid)" 1
  ANSWER='["/pics/a.png"]' "${plugin[@]}" run pick choose
  for _ in $(seq 1 50); do [[ -f $data/got ]] && break; sleep 0.1; done
  expect "the action runs with what was chosen" "$(cat "$data/got" 2>/dev/null)" "/pics/a.png"
  expect "its options reach the picker" "$(asked title mode)" "A picture|open"
  rm -f "$data/got"
  ANSWER='[]' "${plugin[@]}" run pick choose; sleep 1
  expect "cancelled: the action doesn't run" "$(find "$data" -name got 2>/dev/null | wc -l)" 0
  sed -i 's/permissions = \["pick-file"\]/permissions = []/' "$d/plugin.toml"
  "${plugin[@]}" run pick choose >/dev/null 2>&1; expect "refused without the permission" "$?" 1
else
  echo "  skip  (lua not installed)"
fi

echo
if ((fails)); then echo "$fails of $count failed"; exit 1; fi
echo "all $count passed"
