# Numbered migrations: small scripts in migrations/ that bring an existing install up
# to what install.sh sets up today. Sourced by archelon-update, the installer and
# tests/migrations.sh, after lib/common.sh.
# shellcheck shell=bash
#
# A migration is migrations/<unix time>-<what>.sh. It is sourced in a subshell with
# set -Eeuo pipefail and lib/common.sh's helpers (run, as_root, info, warn, has_cmd),
# with ARCHELON_ROOT pointing at the updated repo. Exit 0 when done or when there is
# nothing to do; anything else stops the update and the migration runs again next time.
# Every migration must be safe to run twice and on a machine that never needed it.
#
# Done ones are recorded as empty files named after the migration:
#   user migrations (the default)   ~/.local/state/archelon/migrations/<name>
#   system migrations               /var/lib/archelon/migrations/<name>
# A migration that only changes files outside home says so in a line of its own:
#   # scope: system
# so it runs once per machine instead of once per user.

MIGRATIONS_DIR=${MIGRATIONS_DIR:-$ARCHELON_ROOT/migrations}
MIGRATION_STATE=${MIGRATION_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/archelon/migrations}
MIGRATION_SYSTEM_STATE=${MIGRATION_SYSTEM_STATE:-/var/lib/archelon/migrations}

# Every migration, oldest first, by name (the file name without .sh).
migration_list() {
  local f
  for f in "$MIGRATIONS_DIR"/[0-9]*.sh; do
    [[ -f $f ]] || continue
    f=${f##*/}
    printf '%s\n' "${f%.sh}"
  done | LC_ALL=C sort -t- -k1,1n -k2
}

migration_scope() {
  if grep -qx '# scope: system' "$MIGRATIONS_DIR/$1.sh" 2>/dev/null; then echo system; else echo user; fi
}

migration_marker() {
  if [[ $(migration_scope "$1") = system ]]; then
    printf '%s/%s\n' "$MIGRATION_SYSTEM_STATE" "$1"
  else
    printf '%s/%s\n' "$MIGRATION_STATE" "$1"
  fi
}

# Before the rename, done ones were recorded under archy47/ (the first migrations after it
# move them); they count too, so nothing runs twice.
MIGRATION_LEGACY_STATE=${MIGRATION_LEGACY_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/archy47/migrations}
MIGRATION_LEGACY_SYSTEM_STATE=${MIGRATION_LEGACY_SYSTEM_STATE:-/var/lib/archy47/migrations}

migration_done() {
  local m
  m=$(migration_marker "$1")
  [[ -e $m ]] && return 0
  if [[ $m = "$MIGRATION_SYSTEM_STATE"/* ]]; then
    [[ -e $MIGRATION_LEGACY_SYSTEM_STATE/$1 ]]
  else
    [[ -e $MIGRATION_LEGACY_STATE/$1 ]]
  fi
}

# The migrations this machine (and this user) hasn't run yet, oldest first.
migration_pending() {
  local n
  while IFS= read -r n; do
    migration_done "$n" || printf '%s\n' "$n"
  done < <(migration_list)
}

# Record migrations as done. System ones take a single root call for all of them.
mark_migrations() {
  local n user=() system=()
  for n in "$@"; do
    if [[ $(migration_scope "$n") = system ]]; then system+=("$n"); else user+=("$n"); fi
  done
  if [[ $DRY_RUN = 1 ]]; then
    ((${#user[@]} + ${#system[@]})) && info "[dry-run] would record as done: $*"
    return 0
  fi
  if ((${#user[@]})); then
    mkdir -p "$MIGRATION_STATE"
    for n in "${user[@]}"; do : > "$MIGRATION_STATE/$n"; done
  fi
  if ((${#system[@]})); then
    # shellcheck disable=SC2016  # expanded by the root shell
    as_root sh -c 'd=$1; shift; mkdir -p "$d" && cd "$d" && touch -- "$@"' sh "$MIGRATION_SYSTEM_STATE" "${system[@]}"
  fi
  return 0
}

# Run one migration. Sets MIGRATION_STATUS (0 = done) instead of returning it, so the
# migration's own set -e works (bash ignores -e inside anything whose status is tested).
# shellcheck disable=SC2034  # read by the caller
MIGRATION_STATUS=0
_migration_failed() {
  local st=$?
  log "migration $MIGRATION failed (exit $st): $1"
  exit "$st"
}
run_migration() {
  local name=$1 file=$MIGRATIONS_DIR/$1.sh errexit=0 errtrap
  log "==> migration $name"
  [[ $- == *e* ]] && errexit=1
  errtrap=$(trap -p ERR)
  # The caller's ERR trap (common.sh: die) would fire on the subshell's status.
  set +e
  trap - ERR
  (
    set -Eeuo pipefail
    MIGRATION=$name
    trap '_migration_failed "$BASH_COMMAND"' ERR
    export MIGRATION
    # shellcheck source=/dev/null
    source "$file"
  )
  # shellcheck disable=SC2034
  MIGRATION_STATUS=$?
  eval "${errtrap:-}"
  ((errexit)) && set -e
  return 0
}
