# shellcheck shell=bash
# AI command-line tools that Arch doesn't package, installed from their vendors into
# your home (no root). They download in the background while pacman installs the system.
# Codex comes from the Arch repos instead (packages/apps.txt).

USER_APP_LOG_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/predarch
declare -A USER_APP_PIDS=()

app_claude() {
  has_cmd claude || [[ -x $HOME/.local/bin/claude ]] && { echo "already installed"; return 0; }
  curl -fsSL https://claude.ai/install.sh | bash
  echo "installed $("$HOME/.local/bin/claude" --version 2>/dev/null | head -1)"
}

app_grok() {
  has_cmd grok || [[ -x $HOME/.grok/bin/grok ]] && { echo "already installed"; return 0; }
  curl -fsSL https://x.ai/cli/install.sh | bash
  echo "installed $("$HOME/.grok/bin/grok" --version 2>/dev/null | head -1)"
}

app_antigravity_cli() {
  has_cmd agy || [[ -x $HOME/.local/bin/agy ]] && { echo "already installed"; return 0; }
  curl -fsSL https://antigravity.google/cli/install.sh | bash
  echo "installed $("$HOME/.local/bin/agy" --version 2>/dev/null | head -1)"
}

start_user_apps() {
  step "AI tools"
  local apps=(claude grok antigravity_cli) a
  if [[ $DRY_RUN = 1 ]]; then
    for a in "${apps[@]}"; do info "[dry-run] would install ${a//_/ } into your home"; done
    return 0
  fi
  mkdir -p "$USER_APP_LOG_DIR"
  for a in "${apps[@]}"; do
    ( set -Eeuo pipefail; "app_$a" ) >"$USER_APP_LOG_DIR/$a.log" 2>&1 </dev/null &
    USER_APP_PIDS[$a]=$!
  done
  ok "Claude Code, Grok and Antigravity downloading in the background"
}

wait_user_apps() {
  [[ $DRY_RUN = 1 ]] && return 0
  step "AI tools ready"
  local a failed=0 done=()
  for a in claude grok antigravity_cli; do
    [[ -n ${USER_APP_PIDS[$a]:-} ]] || continue
    if wait "${USER_APP_PIDS[$a]}"; then
      log "$a: $(tail -1 "$USER_APP_LOG_DIR/$a.log")"
      done+=("$a")
    else
      warn "${a//_/ } failed; see $USER_APP_LOG_DIR/$a.log"
      failed=1
    fi
  done
  local names=() a2
  for a2 in "${done[@]}"; do
    case $a2 in claude) names+=("Claude Code") ;; grok) names+=("Grok") ;; antigravity_cli) names+=("Antigravity") ;; esac
  done
  names+=("Codex")
  local joined
  printf -v joined '%s, ' "${names[@]}"
  ok "${joined%, }"
  ((failed)) && warn "re-run ./install.sh to retry the ones that failed"
  return 0
}
