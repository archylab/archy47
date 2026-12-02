# shellcheck shell=bash
# Following signed releases. archelon-update moves an install from one release tag
# (vX.Y.Z) to the next, and only after the tag's signature checks out against
# keys/release-signers from the version the install already runs: a key it already
# trusts, so a push to the repo alone can't change what installs run. The first time an
# install has no key yet (Archelon 0.4.0 and older), it trusts the one the new release
# brings. Plain git and ssh-keygen; no other helpers needed (Settings' --status uses it too).

SIGNERS_PATH=keys/release-signers

# releases (the default) or main: what this install follows. A checkout run through
# distro-dev follows main, as does anyone who chose it with archelon-update --follow main.
follow_mode() {
  local state=${XDG_STATE_HOME:-$HOME/.local/state}/archelon f=${ARCHELON_FOLLOW:-}
  [[ -n $f ]] || f=$(cat "$state/follow" 2>/dev/null || true)
  if [[ -z $f ]]; then
    [[ $(cat "${XDG_STATE_HOME:-$HOME/.local/state}/distro-dev/active" 2>/dev/null) = archelon ]] && f=main || f=releases
  fi
  [[ $f = main ]] && echo main || echo releases
}

# The newest release tag the repo knows (vX.Y.Z only), or nothing.
newest_release() {
  git -C "$1" tag -l 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname 2>/dev/null | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -1
}

# True when version $2 is newer than $1 (both X.Y.Z).
version_newer() {
  [[ $1 != "$2" && $(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1) = "$2" ]]
}

# Check tag $2 in repo $1 against the signers file $3. Prints the reason on failure.
verify_release() {
  local r=$1 tag=$2 signers=$3 out
  [[ -s $signers ]] || { echo "no release key to check it with"; return 1; }
  if [[ $(git -C "$r" cat-file -t "$tag" 2>/dev/null) != tag ]]; then
    echo "$tag isn't a signed release (a plain tag)"
    return 1
  fi
  out=$(git -C "$r" -c gpg.format=ssh -c gpg.ssh.allowedSignersFile="$signers" verify-tag "$tag" 2>&1) && return 0
  echo "$tag's signature doesn't match a trusted release key: $(tail -1 <<<"$out")"
  return 1
}

# The release to move to, verified: prints "<tag> <how>" (how = trusted, or first-key when
# the install had no key yet), prints nothing when there's no newer release, and fails
# with the reason on stderr when the newest release can't be trusted.
#   release_target <repo> <current version> <signers file of the running version, or "">
release_target() {
  local r=$1 current=$2 trusted=$3 tag tmp why
  tag=$(newest_release "$r")
  [[ -n $tag ]] && version_newer "$current" "${tag#v}" || return 0
  if [[ -s $trusted ]]; then
    why=$(verify_release "$r" "$tag" "$trusted") || { echo "$why" >&2; return 1; }
    echo "$tag trusted"
    return 0
  fi
  # No key yet: take the one the release brings, and the release must be signed by it.
  tmp=$(mktemp)
  git -C "$r" show "$tag:$SIGNERS_PATH" > "$tmp" 2>/dev/null || true
  if why=$(verify_release "$r" "$tag" "$tmp"); then
    rm -f "$tmp"
    echo "$tag first-key"
    return 0
  fi
  rm -f "$tmp"
  echo "$why" >&2
  return 1
}

# The signers file of the version in the work tree (what this install trusts now), copied
# to a temp file (the checkout is about to change), or nothing.
trusted_signers() {
  local f=$1/$SIGNERS_PATH tmp
  [[ -s $f ]] || return 0
  tmp=$(mktemp)
  cp "$f" "$tmp"
  echo "$tmp"
}
