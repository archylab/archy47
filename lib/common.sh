# Shared helpers for the Predarch installer. Sourced, not executed.
# shellcheck shell=bash

PREDARCH_ROOT=${PREDARCH_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
DRY_RUN=${DRY_RUN:-0}
PREDARCH_URL=${PREDARCH_URL:-https://github.com/krnblds/predarch}

if [[ -t 1 ]]; then
  _c_step=$'\e[1;36m' _c_ok=$'\e[1;32m' _c_warn=$'\e[1;33m' _c_err=$'\e[1;31m' _c_dim=$'\e[2m' _c_off=$'\e[0m'
else
  _c_step='' _c_ok='' _c_warn='' _c_err='' _c_dim='' _c_off=''
fi

step() { printf '\n%s==> %s%s\n' "$_c_step" "$*" "$_c_off"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '%s  ok%s %s\n' "$_c_ok" "$_c_off" "$*"; }
warn() { printf '%sWARN:%s %s\n' "$_c_warn" "$_c_off" "$*" >&2; }
die()  { printf '%sERROR:%s %s\n' "$_c_err" "$_c_off" "$*" >&2; exit 1; }

# Run a command, or only print it in --dry-run mode.
run() {
  if [[ $DRY_RUN = 1 ]]; then
    printf '%s    [dry-run] %s%s\n' "$_c_dim" "$*" "$_c_off"
  else
    "$@"
  fi
}

# Same, as root.
as_root() {
  if [[ $EUID -eq 0 ]]; then run "$@"; else run sudo "$@"; fi
}

# Install one file from the repo to an absolute path, as root, with a mode.
#   install_root_file system/usr/local/bin/hypr-session /usr/local/bin/hypr-session 755
install_root_file() {
  local src=$PREDARCH_ROOT/$1 dest=$2 mode=${3:-644}
  [[ -f $src ]] || die "missing repo file: $1"
  as_root install -Dm"$mode" "$src" "$dest"
}

# Write stdin to a root-owned file.
write_root_file() {
  local dest=$1 mode=${2:-644} tmp
  tmp=$(mktemp)
  cat > "$tmp"
  if [[ $DRY_RUN = 1 ]]; then
    printf '%s    [dry-run] write %s:%s\n' "$_c_dim" "$dest" "$_c_off"
    sed 's/^/        /' "$tmp"
  else
    as_root install -Dm"$mode" "$tmp" "$dest"
  fi
  rm -f "$tmp"
}

# Print the package names in a list file (comments and blank lines dropped).
read_pkg_list() {
  local f=$PREDARCH_ROOT/packages/$1.txt
  [[ -f $f ]] || die "no package list: packages/$1.txt"
  sed -e 's/#.*//' -e 's/[[:space:]]\+$//' -e '/^$/d' "$f"
}

has_cmd() { command -v "$1" >/dev/null 2>&1; }
has_pkg() { pacman -Qq "$1" >/dev/null 2>&1; }

# Ask a yes/no question; default no. --yes answers yes to everything.
confirm() {
  [[ ${ASSUME_YES:-0} = 1 ]] && return 0
  local ans
  read -rp "$1 [y/N] " ans
  [[ $ans =~ ^[Yy] ]]
}

dmi() { cat "/sys/class/dmi/id/$1" 2>/dev/null || true; }
