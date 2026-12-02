#!/bin/sh
# Archelon, in one command:
#   curl -fsSL https://raw.githubusercontent.com/getarchelon/archelon-linux/main/get.sh | sh
# Fetches the newest Archelon release into ~/.local/share/archelon (or updates it) and
# starts the installer. ARCHELON_REF=main (or a tag) picks another version.
set -eu
REPO=https://github.com/getarchelon/archelon-linux.git
DIR=${ARCHELON_DIR:-$HOME/.local/share/archelon}

[ -f /etc/arch-release ] || { echo "Archelon installs on top of Arch Linux; this isn't Arch." >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo "Run this as your normal user, not root." >&2; exit 1; }
if ! command -v git >/dev/null 2>&1; then
  echo "Installing git first (asks for your password)..."
  sudo pacman -S --needed --noconfirm git >/dev/null
fi
# The newest release (vX.Y.Z); from then on archelon-update only moves to releases signed
# by the key this one brings. Before the first release: main.
TAG=$(git ls-remote --tags --refs "$REPO" 'v*' | sed -n 's|.*refs/tags/\(v[0-9]*\.[0-9]*\.[0-9]*\)$|\1|p' \
      | sort -V | tail -n 1)
REF=${ARCHELON_REF:-${TAG:-main}}
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" fetch -q --tags --force origin
  git -C "$DIR" checkout -q --detach "$REF" 2>/dev/null || git -C "$DIR" pull -q --ff-only
else
  # A copy without git history (installed from the USB image) is swapped for a clone.
  rm -rf "$DIR.new"
  git clone -q --depth 1 --branch "$REF" "$REPO" "$DIR.new"
  rm -rf "$DIR" && mv "$DIR.new" "$DIR"
fi
# The installer asks questions, so give it the terminal even when this ran from a pipe.
exec "$DIR/install.sh" "$@" </dev/tty
