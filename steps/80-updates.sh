# shellcheck shell=bash
# archy47-update: remember which repo this install came from, and record every migration
# as done, since the installer just set up everything they would. archy47-update then
# runs only the migrations added after today.

# shellcheck source=lib/migrations.sh
source "$ARCHY47_ROOT/lib/migrations.sh"

init_updates() {
  local state=${XDG_STATE_HOME:-$HOME/.local/state}/archy47 names=()
  mapfile -t names < <(migration_pending)
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would record ${ARCHY47_ROOT/#$HOME/\~} as this install's repo (for archy47-update)"
    ((${#names[@]})) && info "[dry-run] would mark ${#names[@]} migration(s) as done: ${names[*]}"
    return 0
  fi
  mkdir -p "$state"
  printf '%s\n' "$ARCHY47_ROOT" > "$state/repo"
  ((${#names[@]})) && mark_migrations "${names[@]}"
  info "updates: archy47-update ($(migration_list | wc -l) migration(s) marked done)"
}
