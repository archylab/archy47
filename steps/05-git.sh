# shellcheck shell=bash
# Git with the user's own identity. The questions come first so the rest of the
# install runs unattended; it's applied after packages (git may not exist yet).
#   ARCHELON_GIT_NAME / ARCHELON_GIT_EMAIL answer them without asking.

ask_git_identity() {
  step "Git identity"
  GIT_NAME="" GIT_EMAIL=""
  if has_cmd git; then
    GIT_NAME=$(git config --global user.name 2>/dev/null || true)
    GIT_EMAIL=$(git config --global user.email 2>/dev/null || true)
  fi
  if [[ -n $GIT_NAME && -n $GIT_EMAIL ]]; then
    ok "$GIT_NAME <$GIT_EMAIL>"
    GIT_KEEP=1
    return 0
  fi
  GIT_KEEP=0
  GIT_NAME=${ARCHELON_GIT_NAME:-$GIT_NAME}
  GIT_EMAIL=${ARCHELON_GIT_EMAIL:-$GIT_EMAIL}
  if [[ (-z $GIT_NAME || -z $GIT_EMAIL) && ${ASSUME_YES:-0} != 1 && -t 0 ]]; then
    [[ -n $GIT_NAME ]]  || prompt GIT_NAME "Your name, for git commits:"
    [[ -n $GIT_EMAIL ]] || prompt GIT_EMAIL "Your email, for git commits:"
  fi
  if [[ -n $GIT_NAME && -n $GIT_EMAIL ]]; then
    ok "$GIT_NAME <$GIT_EMAIL>"
  else
    ok "skipped (set it later with git config)"
  fi
}

apply_git_identity() {
  if [[ $GIT_KEEP = 0 && -n $GIT_NAME && -n $GIT_EMAIL ]]; then
    run git config --global user.name "$GIT_NAME"
    run git config --global user.email "$GIT_EMAIL"
  fi
  if [[ $DRY_RUN = 1 ]] || [[ -z $(git config --global init.defaultBranch 2>/dev/null) ]]; then
    run git config --global init.defaultBranch main
  fi
}
