# shellcheck shell=bash
# AI tools that Arch doesn't package, installed from their vendors into your home
# (no root). They download in the background while pacman installs the system.
# Codex comes from the Arch repos instead (packages/apps.txt).

ANTIGRAVITY_PAGE="https://antigravity.google/download?os=linux"
# Used only if the download page can't be read.
ANTIGRAVITY_FALLBACK_URL="https://storage.googleapis.com/antigravity-public/antigravity-hub/2.36.0-5596661662220288/linux-x64/Antigravity.tar.gz"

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

app_antigravity() {
  local dest=$HOME/.local/opt/antigravity
  [[ -x $dest/antigravity ]] && { echo "already installed ($(cat "$dest/.predarch-version" 2>/dev/null || echo "version unknown"))"; return 0; }

  local url
  url=$(curl -fsSL --max-time 20 "$ANTIGRAVITY_PAGE" 2>/dev/null \
    | grep -oE 'https://[^"'\''<> ]*/linux-x64/Antigravity\.tar\.gz' | head -1 || true)
  url=${url:-$ANTIGRAVITY_FALLBACK_URL}
  # The app version is only in the URL (.../antigravity-hub/2.36.0-<build>/...).
  local version
  version=$(grep -oE '/[0-9]+\.[0-9]+\.[0-9]+-' <<<"$url" | tr -d '/-' | head -1)
  echo "downloading $url"

  local tmp
  tmp=$(mktemp -d)
  curl -fsSL --retry 3 -o "$tmp/a.tar.gz" "$url"
  mkdir -p "$tmp/x"
  tar xzf "$tmp/a.tar.gz" -C "$tmp/x" --strip-components=1
  [[ -x $tmp/x/antigravity ]] || { echo "unexpected archive layout"; return 1; }
  rm -rf "$dest"
  mkdir -p "${dest%/*}" "$HOME/.local/bin" "$HOME/.local/share/applications"
  mv "$tmp/x" "$dest"
  rm -rf "$tmp"
  echo "${version:-unknown}" > "$dest/.predarch-version"

  ln -sf "$dest/antigravity" "$HOME/.local/bin/antigravity"
  cat > "$HOME/.local/share/applications/antigravity.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Antigravity
Comment=Google's agent-first coding app
Exec=$dest/antigravity --ozone-platform-hint=auto %U
Icon=applications-development
Terminal=false
Categories=Development;IDE;
StartupWMClass=Antigravity
EOF
  echo "installed ${version:-latest}"
}

start_user_apps() {
  step "AI tools (in the background)"
  local apps=(claude grok antigravity_cli antigravity) a
  if [[ $DRY_RUN = 1 ]]; then
    for a in "${apps[@]}"; do info "[dry-run] would install ${a//_/ } into your home"; done
    return 0
  fi
  mkdir -p "$USER_APP_LOG_DIR"
  for a in "${apps[@]}"; do
    ( set -Eeuo pipefail; "app_$a" ) >"$USER_APP_LOG_DIR/$a.log" 2>&1 </dev/null &
    USER_APP_PIDS[$a]=$!
  done
  info "Claude Code, Grok, Antigravity CLI and app: downloading"
}

wait_user_apps() {
  [[ $DRY_RUN = 1 ]] && return 0
  step "AI tools"
  local a failed=0
  for a in claude grok antigravity_cli antigravity; do
    [[ -n ${USER_APP_PIDS[$a]:-} ]] || continue
    if wait "${USER_APP_PIDS[$a]}"; then
      ok "${a//_/ }: $(tail -1 "$USER_APP_LOG_DIR/$a.log")"
    else
      warn "${a//_/ } failed; see $USER_APP_LOG_DIR/$a.log"
      failed=1
    fi
  done
  ((failed)) && info "Re-run ./install.sh to retry; everything else is already done."
  return 0
}
