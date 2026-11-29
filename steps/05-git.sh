# shellcheck shell=bash
# Git with the user's own identity. The questions come first so the rest of the
# install runs unattended; it's applied after packages (git may not exist yet).
#   PREDARCH_GIT_NAME / PREDARCH_GIT_EMAIL answer them without asking.

ask_git_identity() {
  step "Git"
  GIT_NAME="" GIT_EMAIL=""
  if has_cmd git; then
    GIT_NAME=$(git config --global user.name 2>/dev/null || true)
    GIT_EMAIL=$(git config --global user.email 2>/dev/null || true)
  fi
  if [[ -n $GIT_NAME && -n $GIT_EMAIL ]]; then
    ok "already set up: $GIT_NAME <$GIT_EMAIL>"
    GIT_KEEP=1
    return 0
  fi
  GIT_KEEP=0
  GIT_NAME=${PREDARCH_GIT_NAME:-$GIT_NAME}
  GIT_EMAIL=${PREDARCH_GIT_EMAIL:-$GIT_EMAIL}
  if [[ (-z $GIT_NAME || -z $GIT_EMAIL) && ${ASSUME_YES:-0} != 1 && -t 0 ]]; then
    info "Your name and email go into the commits you make. They stay on this machine."
    [[ -n $GIT_NAME ]]  || read -rp "    Name for git commits:  " GIT_NAME
    [[ -n $GIT_EMAIL ]] || read -rp "    Email for git commits: " GIT_EMAIL
  fi
  if [[ -n $GIT_NAME && -n $GIT_EMAIL ]]; then
    ok "will use: $GIT_NAME <$GIT_EMAIL>"
  else
    info "skipped; set it later with git config --global user.name / user.email"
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
