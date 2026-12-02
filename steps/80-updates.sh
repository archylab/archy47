# shellcheck shell=bash
# archelon-update: remember which repo this install came from, and record every migration
# as done, since the installer just set up everything they would. archelon-update then
# runs only the migrations added after today.

# shellcheck source=lib/migrations.sh
source "$ARCHELON_ROOT/lib/migrations.sh"

init_updates() {
  local state=${XDG_STATE_HOME:-$HOME/.local/state}/archelon names=()
  mapfile -t names < <(migration_pending)
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would record ${ARCHELON_ROOT/#$HOME/\~} as this install's repo (for archelon-update)"
    ((${#names[@]})) && info "[dry-run] would mark ${#names[@]} migration(s) as done: ${names[*]}"
    return 0
  fi
  mkdir -p "$state"
  printf '%s\n' "$ARCHELON_ROOT" > "$state/repo"
  ((${#names[@]})) && mark_migrations "${names[@]}"
  info "updates: archelon-update ($(migration_list | wc -l) migration(s) marked done)"
}
