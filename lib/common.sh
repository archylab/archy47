# Shared helpers for the Archy47 installer. Sourced, not executed.
# shellcheck shell=bash
#
# Output: each stage is one line on screen (a spinner, then a check mark and a short
# summary). Everything the commands print goes to $LOG, which is shown only if
# something fails. --dry-run (or VERBOSE=1) prints every step instead.

ARCHY47_ROOT=${ARCHY47_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
DRY_RUN=${DRY_RUN:-0}
ARCHY47_URL=${ARCHY47_URL:-https://github.com/archylab/archy47}
LOG_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/archy47
LOG=${ARCHY47_LOG:-$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log}
mkdir -p "$LOG_DIR" 2>/dev/null || true

FANCY=0
[[ -t 1 && ${TERM:-dumb} != dumb ]] && FANCY=1
if ((FANCY)); then
  C_ACC=$'\e[38;2;225;29;72m' C_OK=$'\e[38;2;134;239;172m' C_WARN=$'\e[38;2;252;211;77m'
  C_ERR=$'\e[38;2;248;113;113m' C_DIM=$'\e[38;2;150;140;146m' C_B=$'\e[1m' C_OFF=$'\e[0m' CLR=$'\r\e[K'
else
  C_ACC='' C_OK='' C_WARN='' C_ERR='' C_DIM='' C_B='' C_OFF='' CLR=''
fi

verbose() { [[ $DRY_RUN = 1 || ${VERBOSE:-0} = 1 ]] || ((!FANCY)); }
log() { printf '%s\n' "$*" >>"$LOG" 2>/dev/null || true; }

# ---- the live status line ----------------------------------------------------
STEP_TITLE="" STEP_OPEN=0 SPIN_PID="" SPIN_FILE=""

spin_start() {
  verbose && return 0
  [[ -n $SPIN_FILE ]] || SPIN_FILE=$(mktemp)
  printf '%s' "$1" >"$SPIN_FILE"
  [[ -n $SPIN_PID ]] && return 0
  (
    frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏) i=0
    trap 'exit 0' TERM
    while :; do
      printf '%s  %s%s%s  %s' "$CLR" "$C_ACC" "${frames[i++ % 10]}" "$C_OFF" "$(<"$SPIN_FILE")"
      sleep 0.08
    done
  ) &
  SPIN_PID=$!
}
spin_text() { [[ -n $SPIN_FILE ]] && printf '%s' "$1" >"$SPIN_FILE"; return 0; }
spin_stop() {
  [[ -n $SPIN_PID ]] || return 0
  kill "$SPIN_PID" 2>/dev/null
  wait "$SPIN_PID" 2>/dev/null || true
  SPIN_PID=""
  printf '%s' "$CLR"
}
_cleanup() { spin_stop; [[ -n $SPIN_FILE ]] && rm -f "$SPIN_FILE"; return 0; }
trap _cleanup EXIT
# Any command that fails (under set -e) ends with a clear message and the log,
# never silently. Set -E in the caller so functions inherit it.
_on_error() {
  local status=$? cmd=$BASH_COMMAND
  trap - ERR
  die "this step failed (exit $status): ${cmd:0:160}"
}
trap _on_error ERR

title_fmt() { printf '%s%-24s%s' "$C_B" "$1" "$C_OFF"; }

# A bar on the status line:  progress 54 73 "installing"
progress() {
  local n=$1 total=$2 label=${3:-} width=24 filled bar rest
  ((total > 0)) || return 0
  ((n > total)) && n=$total
  filled=$((n * width / total))
  printf -v bar '%*s' "$filled" ''; bar=${bar// /━}
  printf -v rest '%*s' "$((width - filled))" ''; rest=${rest// /─}
  spin_text "$(title_fmt "$STEP_TITLE")  $C_ACC$bar$C_DIM$rest  $n/$total $label$C_OFF"
}

# ---- what the steps call -------------------------------------------------------
step() {
  [[ $STEP_OPEN = 1 ]] && ok ""
  STEP_TITLE=$1 STEP_OPEN=1
  log "==> $1"
  if verbose; then printf '\n%s==>%s %s%s%s\n' "$C_ACC" "$C_OFF" "$C_B" "$1" "$C_OFF"; return 0; fi
  spin_start "$(title_fmt "$1")"
}
ok() {
  log "  ok $*"
  if verbose; then
    [[ -n $* ]] && printf '%s  ✓%s %s\n' "$C_OK" "$C_OFF" "$*"
    STEP_OPEN=0; return 0
  fi
  if [[ $STEP_OPEN = 1 ]]; then
    spin_stop
    printf '  %s✓%s  %s  %s%s%s\n' "$C_OK" "$C_OFF" "$(title_fmt "$STEP_TITLE")" "$C_DIM" "$*" "$C_OFF"
    STEP_OPEN=0
  elif [[ -n $* ]]; then
    printf '  %s✓%s  %s  %s%s%s\n' "$C_OK" "$C_OFF" "$(title_fmt "")" "$C_DIM" "$*" "$C_OFF"
  fi
}
info() {
  log "    $*"
  verbose && printf '    %s\n' "$*"
  return 0
}
warn() {
  log "WARN $*"
  local was=$SPIN_PID
  spin_stop
  printf '  %s!%s  %s\n' "$C_WARN" "$C_OFF" "$*" >&2
  [[ -n $was && $STEP_OPEN = 1 ]] && spin_start "$(title_fmt "$STEP_TITLE")"
  return 0
}
die() {
  log "ERROR $*"
  spin_stop
  printf '\n  %s✗%s  %s%s%s\n     %s\n' "$C_ERR" "$C_OFF" "$C_B" "${STEP_TITLE:-Archy47}" "$C_OFF" "$*" >&2
  if [[ -s $LOG ]] && ! verbose; then
    printf '\n%s' "$C_DIM" >&2
    tail -n 15 "$LOG" | sed 's/^/     /' >&2
    printf '%s\n     Full log: %s\n' "$C_OFF" "$LOG" >&2
  fi
  exit 1
}

# Ask on the terminal (the spinner pauses while waiting).  prompt VAR "Question"
prompt() {
  local __var=$1 __msg=$2 __ans=""
  spin_stop
  read -rp "$(printf '  %s?%s  %s ' "$C_ACC" "$C_OFF" "$__msg")" __ans </dev/tty || true
  printf -v "$__var" '%s' "$__ans"
  [[ $STEP_OPEN = 1 ]] && ! verbose && spin_start "$(title_fmt "$STEP_TITLE")"
  return 0
}

# Ask a yes/no question; default no. --yes answers yes to everything.
confirm() {
  [[ ${ASSUME_YES:-0} = 1 ]] && return 0
  local ans
  prompt ans "$1 [y/N]"
  [[ $ans =~ ^[Yy] ]]
}

# ---- running commands ------------------------------------------------------------
# Run a command with its output going to the log (or only print it in --dry-run).
run() {
  if [[ $DRY_RUN = 1 ]]; then
    printf '%s    [dry-run] %s%s\n' "$C_DIM" "$*" "$C_OFF"
    return 0
  fi
  log "\$ $*"
  if verbose; then
    "$@" 2>&1 | tee -a "$LOG"
    return "${PIPESTATUS[0]}"
  fi
  "$@" >>"$LOG" 2>&1
}

# Same, as root: sudo, or what ARCHY47_SUDO says (archy47-update uses pkexec without a terminal).
as_root() {
  if [[ $EUID -eq 0 ]]; then run "$@"; else run "${ARCHY47_SUDO:-sudo}" "$@"; fi
}

# Install one file from the repo to an absolute path, as root, with a mode.
#   install_root_file system/usr/local/bin/hypr-session /usr/local/bin/hypr-session 755
install_root_file() {
  local src=$ARCHY47_ROOT/$1 dest=$2 mode=${3:-644}
  [[ -f $src ]] || die "missing repo file: $1"
  as_root install -Dm"$mode" "$src" "$dest"
}

# Write stdin to a root-owned file.
write_root_file() {
  local dest=$1 mode=${2:-644} tmp
  tmp=$(mktemp)
  cat > "$tmp"
  if [[ $DRY_RUN = 1 ]]; then
    printf '%s    [dry-run] write %s:%s\n' "$C_DIM" "$dest" "$C_OFF"
    sed 's/^/        /' "$tmp"
  else
    as_root install -Dm"$mode" "$tmp" "$dest"
  fi
  rm -f "$tmp"
}

# Print the package names in a list file (comments and blank lines dropped).
read_pkg_list() {
  local f=$ARCHY47_ROOT/packages/$1.txt
  [[ -f $f ]] || die "no package list: packages/$1.txt"
  sed -e 's/#.*//' -e 's/[[:space:]]\+$//' -e '/^$/d' "$f"
}

has_cmd() { command -v "$1" >/dev/null 2>&1; }
has_pkg() { pacman -Qq "$1" >/dev/null 2>&1; }
dmi() { cat "${HW_ROOT:-}/sys/class/dmi/id/$1" 2>/dev/null || true; }

banner() {
  local version
  version=$(<"$ARCHY47_ROOT/VERSION")
  printf '\n'
  if ((FANCY)) && [[ -f $ARCHY47_ROOT/branding/logo/logo.ansi ]]; then
    sed 's/^/     /' "$ARCHY47_ROOT/branding/logo/logo.ansi"
    printf '\n     %sARCHY47%s %sv%s%s\n' "$C_B" "$C_OFF" "$C_DIM" "$version" "$C_OFF"
    printf '     %sAgentic Linux, for gamers and developers%s\n\n' "$C_DIM" "$C_OFF"
  else
    printf 'Archy47 v%s: Agentic Linux, for gamers and developers\n\n' "$version"
  fi
}
