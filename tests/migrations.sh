#!/usr/bin/env bash
# archy47-update and its migrations, in a throwaway home: order, records, failures,
# fresh installs, --dry-run, and each real migration on old and edited configs.
# Nothing outside a temp folder is touched; root steps go to a fake sudo.
# Run: tests/migrations.sh
# shellcheck disable=SC2016,SC2012,SC2153  # migration bodies are literal; names are plain
set -uo pipefail
ARCHY47_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export ARCHY47_ROOT DRY_RUN=0 HOME=$TMP/home XDG_CONFIG_HOME=$TMP/home/.config \
  XDG_STATE_HOME=$TMP/home/.local/state XDG_CACHE_HOME=$TMP/home/.cache ARCHY47_LOG=$TMP/log
unset HYPRLAND_INSTANCE_SIGNATURE ARCHY47_DIR   # never reload the real desktop
mkdir -p "$HOME"
# shellcheck source=/dev/null
source "$ARCHY47_ROOT/lib/common.sh"
trap - ERR
trap 'rm -rf "$TMP"' EXIT

# Root steps: commands on /usr are only logged, the rest (system markers in $TMP) run.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/fake-sudo" <<EOF
#!/bin/sh
echo "\$*" >> "$TMP/root.log"
case " \$* " in *" /usr/"*|*" /etc/"*) exit 0 ;; esac
exec "\$@"
EOF
chmod +x "$TMP/bin/fake-sudo"
export ARCHY47_SUDO=$TMP/bin/fake-sudo ARCHY47_OS_RELEASE=$TMP/os-release ARCHY47_SELF=$TMP/usr-local-bin/archy47-update
VERSION=$(<"$ARCHY47_ROOT/VERSION")

FAILS=0 COUNT=0
expect() {   # expect LABEL GOT WANT
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}
migrate() { run_migration "$W" >>"$TMP/out2" 2>&1; }
flat() { tr '\n' ' ' | sed 's/ $//'; }

# A fresh set of state folders and made-up migrations.
fixture() {
  export MIGRATIONS_DIR=$TMP/$1/migrations MIGRATION_STATE=$TMP/$1/user MIGRATION_SYSTEM_STATE=$TMP/$1/system
  RAN=$TMP/$1/ran
  mkdir -p "$MIGRATIONS_DIR"
  mig 1700000300-c 'echo c >> "$RAN"'
  mig 1700000100-a 'echo a >> "$RAN"'
  mig 900000000-early 'echo early >> "$RAN"'
  mig 1700000200-b '# scope: system' 'echo b >> "$RAN"'
  export RAN
}
mig() { local n=$1; shift; printf '%s\n' "# shellcheck shell=bash" "$@" > "$MIGRATIONS_DIR/$n.sh"; }
update() { "$ARCHY47_ROOT/system/usr/local/bin/archy47-update" --no-pull --no-upgrade "$@" </dev/null >"$TMP/out" 2>&1; }

# shellcheck source=/dev/null
source "$ARCHY47_ROOT/lib/migrations.sh"

echo "== order and records"
fixture one
# shellcheck source=/dev/null
source "$ARCHY47_ROOT/lib/migrations.sh"
expect "sorted by number, not text" "$(migration_list | flat)" "900000000-early 1700000100-a 1700000200-b 1700000300-c"
expect "scope from '# scope: system'" "$(migration_scope 1700000200-b) $(migration_scope 1700000100-a)" "system user"
update --dry-run; st=$?
expect "--dry-run exits 0" "$st" 0
expect "--dry-run lists all four" "$(grep -c 'would run' "$TMP/out")" 4
expect "--dry-run runs and records nothing" "$(cat "$RAN" 2>/dev/null; ls "$MIGRATION_STATE" "$MIGRATION_SYSTEM_STATE" 2>/dev/null)" ""
update; st=$?
expect "update exits 0" "$st" 0
expect "ran once each, oldest first" "$(flat < "$RAN")" "early a b c"
expect "user ones recorded per user" "$(ls "$MIGRATION_STATE" | flat)" "1700000100-a 1700000300-c 900000000-early"
expect "system one recorded per machine" "$(ls "$MIGRATION_SYSTEM_STATE")" "1700000200-b"
expect "installs itself to /usr/local/bin" "$(grep -c "install -Dm755 .* $TMP/usr-local-bin/archy47-update" "$TMP/root.log")" 1
expect "os-release gets the version" "$(grep -c "^VERSION=\"$VERSION\"$" "$ARCHY47_OS_RELEASE") $(grep -cx /usr/local/lib/archy47/apply-os-release "$TMP/root.log")" "1 1"
expect "says the version and commit" "$(grep -cE "Archy47 v$VERSION \(([0-9a-f]{7,}|no git history)\) is up to date" "$TMP/out")" 1
: > "$TMP/root.log"
update; st=$?
expect "same version: os-release left alone" "$(grep -cx /usr/local/lib/archy47/apply-os-release "$TMP/root.log")" 0
expect "second run: nothing runs again" "$st $(flat < "$RAN")" "0 early a b c"
expect "second run says none" "$(grep -c 'none to run' "$TMP/out")" 1

sed -i 's/^VERSION=.*/VERSION="0.0.1"/' "$ARCHY47_OS_RELEASE"
update --dry-run
expect "--dry-run: would set the new version" "$(grep -c "would set os-release to Archy47 $VERSION (now: 0.0.1)" "$TMP/out")" 1
update
expect "new version: os-release updated" "$(grep -c "^VERSION=\"$VERSION\"$" "$ARCHY47_OS_RELEASE")" 1

echo "== --status and --auto"
# A fake systemctl: records calls; a timer counts as enabled while its unit file exists.
printf '#!/bin/sh\necho "$*" >> "%s/systemctl.log"\ncase "$*" in *is-enabled*) [ -f "%s/systemd/user/archy47-update.timer" ] ;; esac\n' \
  "$TMP" "$XDG_CONFIG_HOME" > "$TMP/bin/systemctl"
chmod +x "$TMP/bin/systemctl"
upd() { PATH=$TMP/bin:$PATH "$ARCHY47_ROOT/system/usr/local/bin/archy47-update" "$@" </dev/null; }
field() { python3 -c "import json,sys; print(json.loads(sys.argv[1])[sys.argv[2]])" "$1" "$2"; }
json=$(upd --status)
expect "--status is JSON with the repo's version" "$(field "$json" version)" "$VERSION"
expect "--status: pending fixes counted" "$(field "$json" pending)" "$(migration_pending | wc -l)"
sed -i 's/^VERSION=.*/VERSION="0.0.1"/' "$ARCHY47_OS_RELEASE"
json=$(upd --status)
expect "--status: an old os-release means an update is needed" "$(field "$json" system) $(field "$json" needed)" "0.0.1 True"
expect "--status: not automatic yet" "$(field "$json" auto)" "False"
upd --auto on >/dev/null
expect "--auto on: an hourly timer, enabled" \
  "$(grep -c '^OnUnitActiveSec=1h$' "$XDG_CONFIG_HOME/systemd/user/archy47-update.timer") $(grep -c 'enable --now archy47-update.timer' "$TMP/systemctl.log")" "1 1"
expect "--auto on: runs the updater without pacman, quietly" \
  "$(grep -c -- '--no-upgrade --background$' "$XDG_CONFIG_HOME/systemd/user/archy47-update.service")" 1
expect "--status: automatic now" "$(field "$(upd --status)" auto)" "True"
upd --auto off >/dev/null
expect "--auto off: timer gone" "$([[ -e $XDG_CONFIG_HOME/systemd/user/archy47-update.timer ]] && echo left || echo gone) $(field "$(upd --status)" auto)" "gone False"
sed -i "s/^VERSION=.*/VERSION=\"$VERSION\"/" "$ARCHY47_OS_RELEASE"

echo "== one update at a time"
LOCK=$XDG_STATE_HOME/archy47/update.pid
expect "lock removed after a run" "$([[ -e $LOCK ]] && echo left || echo gone)" gone
echo "$$" > "$LOCK"; update; st=$?
expect "a running update blocks another" "$st $(grep -c 'another archy47-update is running' "$TMP/out")" "1 1"
sleep 0 & dead=$!; wait "$dead"; echo "$dead" > "$LOCK"; update; st=$?
expect "a stale lock doesn't" "$st" 0
rm -f "$LOCK"

echo "== a failing migration stops the update"
fixture two
mig 1700000250-broken 'echo broken >> "$RAN"' 'false' 'echo never >> "$RAN"'
update; st=$?
expect "update fails" "$st" 1
expect "stops at the failure" "$(flat < "$RAN")" "early a b broken"
expect "failed one isn't recorded" "$(migration_done 1700000250-broken && echo yes || echo no)" no
expect "the ones after it aren't run" "$(migration_done 1700000300-c && echo yes || echo no)" no
expect "says which one failed" "$(grep -c 'migration 1700000250-broken failed' "$TMP/out")" 1
mig 1700000250-broken 'echo fixed >> "$RAN"'
update; st=$?
expect "after the fix, the rest run" "$st $(flat < "$RAN")" "0 early a b broken fixed c"

echo "== fresh install"
fixture three
# shellcheck source=/dev/null
source "$ARCHY47_ROOT/steps/80-updates.sh"
init_updates >>"$TMP/out2" 2>&1
expect "every migration marked done" "$(migration_pending | wc -l)" 0
expect "none ran" "$(cat "$RAN" 2>/dev/null)" ""
expect "repo recorded" "$(cat "$XDG_STATE_HOME/archy47/repo")" "$ARCHY47_ROOT"
update --dry-run
expect "then --dry-run has none to run" "$(grep -c 'none to run' "$TMP/out")" 1
mig 1800000000-new 'echo new >> "$RAN"'
update
expect "a later migration still runs" "$(flat < "$RAN")" "new"

echo "== repo migrations"
export MIGRATIONS_DIR=$ARCHY47_ROOT/migrations
for f in "$MIGRATIONS_DIR"/*.sh; do
  n=${f##*/}
  expect "$n: named <unix time>-<name>.sh" "$([[ $n =~ ^[0-9]{10}-[a-z0-9-]+\.sh$ ]] && echo yes)" yes
  expect "$n: parses" "$(bash -n "$f" 2>&1)" ""
done

echo "== 1795990000-workspace-wraparound"
W=1795990000-workspace-wraparound
CONF=$XDG_CONFIG_HOME/hypr
LOOK=$CONF/user/look.lua
NEW=$ARCHY47_ROOT/config/hypr/user/look.lua
OLD_LINE='  animations = { enabled = true, workspace_wraparound = true },  -- wrapping last->first slides the right way'
NEW_LINE='  animations = { enabled = true, workspace_wraparound = false },  -- the row never wraps; wraparound made desktop->1 slide the wrong way'
expect "repo look.lua has the new line" "$(grep -cxF -- "$NEW_LINE" "$NEW")" 1
reset_conf() { rm -rf "$CONF" "$HOME/.config/archy47-backup"; mkdir -p "$CONF/user"; }
old_look() { awk -v old="$OLD_LINE" -v new="$NEW_LINE" '$0 == new { print old; next } { print }' "$NEW" > "$LOOK"; }

reset_conf; old_look
migrate
expect "old copy: done" "$MIGRATION_STATUS" 0
expect "old copy: now the same as the repo's" "$(cmp -s "$LOOK" "$NEW" && echo same)" same
expect "old copy: backed up" "$(grep -cxF -- "$OLD_LINE" "$HOME"/.config/archy47-backup/*/hypr/user/look.lua)" 1
sleep 1; migrate
expect "second run: no change, no new backup" "$MIGRATION_STATUS $(cmp -s "$LOOK" "$NEW" && echo same) $(ls "$HOME/.config/archy47-backup" | wc -l)" "0 same 1"

reset_conf
printf 'hl.config({\n  animations = { enabled = false, workspace_wraparound=true },\n})\n' > "$LOOK"
migrate
expect "edited line: only true -> false" "$MIGRATION_STATUS $(sed -n 2p "$LOOK")" "0   animations = { enabled = false, workspace_wraparound=false },"

reset_conf
printf -- '-- workspace_wraparound = true\n' > "$LOOK"
migrate
expect "commented-out line: left alone" "$MIGRATION_STATUS $(cat "$LOOK")" "0 -- workspace_wraparound = true"

reset_conf; rm -rf "$CONF/user"; mkdir -p "$TMP/checkout"
awk -v old="$OLD_LINE" -v new="$NEW_LINE" '$0 == new { print old; next } { print }' "$NEW" > "$TMP/checkout/look.lua"
mkdir -p "$CONF/user"; ln -s "$TMP/checkout/look.lua" "$LOOK"
migrate
expect "link into a checkout: left alone" "$MIGRATION_STATUS $(grep -cxF -- "$OLD_LINE" "$TMP/checkout/look.lua")" "0 1"

reset_conf; rm -rf "$CONF/user"
migrate
expect "no look.lua: nothing to do" "$MIGRATION_STATUS" 0

# Hyprland's check: a fake check.sh that rejects wraparound = false when told to.
fake_hypr() {   # fake_hypr ok|reject|broken
  reset_conf; old_look
  : > "$CONF/hyprland.lua"
  printf '#!/bin/sh\necho "$*" >> "%s/check.log"\n' "$TMP" > "$CONF/check.sh"
  case $1 in
    reject) printf 'grep -q "wraparound = false" "%s" && exit 1\nexit 0\n' "$LOOK" >> "$CONF/check.sh" ;;
    broken) echo 'exit 1' >> "$CONF/check.sh" ;;
  esac
  chmod +x "$CONF/check.sh"
  printf '#!/bin/sh\n' > "$TMP/bin/Hyprland"; chmod +x "$TMP/bin/Hyprland"
  rm -f "$TMP/check.log"
}
PATH=$TMP/bin:$PATH

fake_hypr ok; migrate
expect "valid config: checked, then reloaded" "$MIGRATION_STATUS $(flat < "$TMP/check.log")" "0  --reload"
fake_hypr reject; migrate
expect "rejected: fails, old file put back" "$MIGRATION_STATUS $(grep -cxF -- "$OLD_LINE" "$LOOK")" "1 1"
fake_hypr broken; migrate
expect "already broken before: applies, doesn't fail" "$MIGRATION_STATUS $(cmp -s "$LOOK" "$NEW" && echo same)" "0 same"

echo "== 1795993985-update-launcher-entry"
E=1795993985-update-launcher-entry
export ARCHY47_APPLICATIONS=$TMP/applications
: > "$TMP/root.log"
expect "is a system migration" "$(migration_scope $E)" system
run_migration $E >>"$TMP/out2" 2>&1
expect "installs the entry as root" "$MIGRATION_STATUS $(grep -c "install -Dm644 .*/archy47-update.desktop $TMP/applications/archy47-update.desktop" "$TMP/root.log")" "0 1"
mkdir -p "$ARCHY47_APPLICATIONS"; cp "$ARCHY47_ROOT/system/usr/local/share/applications/archy47-update.desktop" "$ARCHY47_APPLICATIONS/"
: > "$TMP/root.log"; run_migration $E >>"$TMP/out2" 2>&1
expect "already there: no root call" "$MIGRATION_STATUS $(wc -l < "$TMP/root.log")" "0 0"
expect "entry runs archy47-update in a terminal" \
  "$(grep -c '^Exec=ghostty .*-e /usr/local/bin/archy47-update$' "$ARCHY47_ROOT/system/usr/local/share/applications/archy47-update.desktop")" 1
if has_cmd desktop-file-validate; then
  expect "entry passes desktop-file-validate" "$(desktop-file-validate "$ARCHY47_ROOT/system/usr/local/share/applications/archy47-update.desktop" 2>&1)" ""
fi

echo "== 1796001789-bar-without-border"
B=1796001789-bar-without-border
DMS=$XDG_CONFIG_HOME/dms
bars() { python3 -c "import json,sys; print(' '.join(str(b.get('borderEnabled')) for b in json.load(open(sys.argv[1]))['barConfigs']))" "$DMS/settings.json"; }
mkdir -p "$DMS"
printf '%s' '{"fontFamily":"Inter","barConfigs":[{"id":"default","borderEnabled":true,"borderColor":"primary","borderThickness":1,"borderOpacity":0.7},{"id":"mine","borderEnabled":true,"borderColor":"secondary","borderThickness":2,"borderOpacity":1}]}' > "$DMS/settings.json"
run_migration "$B" >>"$TMP/out2" 2>&1
expect "stock bar border removed, your own kept" "$MIGRATION_STATUS $(bars)" "0 False True"
expect "other settings untouched" "$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['fontFamily'])" "$DMS/settings.json")" "Inter"
run_migration "$B" >>"$TMP/out2" 2>&1
expect "second run: no change" "$MIGRATION_STATUS $(bars)" "0 False True"
rm -f "$DMS/settings.json"
run_migration "$B" >>"$TMP/out2" 2>&1
expect "no shell settings yet: nothing to do" "$MIGRATION_STATUS" 0

echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
