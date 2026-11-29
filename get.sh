#!/bin/sh
# Predarch, in one command:
#   curl -fsSL https://raw.githubusercontent.com/krnblds/predarch/main/get.sh | sh
# Fetches Predarch into ~/.local/share/predarch (or updates it) and starts the installer.
set -eu
REPO=https://github.com/krnblds/predarch.git
DIR=${PREDARCH_DIR:-$HOME/.local/share/predarch}

[ -f /etc/arch-release ] || { echo "Predarch installs on top of Arch Linux; this isn't Arch." >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo "Run this as your normal user, not root." >&2; exit 1; }
if ! command -v git >/dev/null 2>&1; then
  echo "Installing git first (asks for your password)..."
  sudo pacman -S --needed --noconfirm git >/dev/null
fi
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" pull -q --ff-only
else
  git clone -q --depth 1 "$REPO" "$DIR"
fi
# The installer asks questions, so give it the terminal even when this ran from a pipe.
exec "$DIR/install.sh" "$@" </dev/tty
