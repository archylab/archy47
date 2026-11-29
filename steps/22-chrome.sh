# shellcheck shell=bash
# Google Chrome, the default browser. Arch doesn't package it, so it's built from the
# AUR's google-chrome package, which only repackages Google's own download. Before
# building, the build script is checked: every download must come from dl.google.com
# and be checksum-verified. If that check or the build fails, Firefox is installed instead.

CHROME_AUR=https://aur.archlinux.org/google-chrome.git

chrome_pkgbuild_ok() {   # chrome_pkgbuild_ok DIR
  local dir=$1 urls
  # Every remote source, any architecture.
  urls=$(cd "$dir" && bash -c 'source PKGBUILD; printf "%s\n" "${source[@]}" "${source_x86_64[@]}"' 2>/dev/null \
    | grep -E '^[a-z+]+://' || true)
  [[ -n $urls ]] || { log "chrome: no remote sources found"; return 1; }
  if grep -vqE '^https://dl\.google\.com/' <<<"$urls"; then
    log "chrome: unexpected download source: $(grep -vE '^https://dl\.google\.com/' <<<"$urls")"
    return 1
  fi
  # The Chrome package itself must have a real checksum.
  if grep -qE "sha(256|512)sums_x86_64=\(['\"]?SKIP" "$dir/PKGBUILD" \
     || ! grep -qE "sha(256|512)sums_x86_64=\(['\"][0-9a-f]{64}" "$dir/PKGBUILD"; then
    log "chrome: no checksum for the Chrome package"
    return 1
  fi
}

install_browser() {
  step "Browser"
  if has_pkg google-chrome; then
    set_default_browser
    ok "Google Chrome (already installed)"
    return 0
  fi
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would build google-chrome from the AUR (sources checked: dl.google.com only)"
    info "[dry-run] and make it the default browser"
    return 0
  fi

  local tmp
  tmp=$(mktemp -d)
  if run git clone -q --depth 1 "$CHROME_AUR" "$tmp/google-chrome" \
     && chrome_pkgbuild_ok "$tmp/google-chrome" \
     && (cd "$tmp/google-chrome" && run makepkg -si --noconfirm --needed); then
    rm -rf "$tmp"
    set_default_browser
    ok "Google Chrome, set as default"
  else
    rm -rf "$tmp"
    warn "couldn't install Google Chrome (see the log); installing Firefox instead"
    as_root pacman -S --needed --noconfirm firefox
    ok "Firefox"
  fi
}

set_default_browser() {
  [[ $DRY_RUN = 1 ]] && return 0
  has_cmd xdg-settings && run xdg-settings set default-web-browser google-chrome.desktop
  has_cmd xdg-mime && run xdg-mime default google-chrome.desktop \
    x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml
  return 0
}
