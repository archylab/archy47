#!/bin/sh
# Archy47, in one command:
#   curl -fsSL https://raw.githubusercontent.com/archylab/archy47/main/get.sh | sh
# Fetches Archy47 into ~/.local/share/archy47 (or updates it) and starts the installer.
set -eu
REPO=https://github.com/archylab/archy47.git
DIR=${ARCHY47_DIR:-$HOME/.local/share/archy47}

[ -f /etc/arch-release ] || { echo "Archy47 installs on top of Arch Linux; this isn't Arch." >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo "Run this as your normal user, not root." >&2; exit 1; }
if ! command -v git >/dev/null 2>&1; then
  echo "Installing git first (asks for your password)..."
  sudo pacman -S --needed --noconfirm git >/dev/null
fi
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" pull -q --ff-only
elif [ -d "$DIR" ]; then
  # A copy without git history (installed from the USB image): swap it for a clone.
  rm -rf "$DIR.new"
  git clone -q --depth 1 "$REPO" "$DIR.new"
  rm -rf "$DIR" && mv "$DIR.new" "$DIR"
else
  git clone -q --depth 1 "$REPO" "$DIR"
fi
# The installer asks questions, so give it the terminal even when this ran from a pipe.
exec "$DIR/install.sh" "$@" </dev/tty
