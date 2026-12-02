# shellcheck shell=bash
# Installer questions in Archelon's look: lists you move through with the arrow keys
# (type to narrow the long ones), yes/no toggles, text and password fields. Each answered
# question folds into one line, like the installer's finished steps:
#
#   ✓  Time zone                 Europe/London
#
# A terminal without colours gets plain numbered prompts; UI_AUTO=1 answers every
# question with its default (unattended test installs). Needs lib/common.sh.
#
#   ui_choose VAR "Label" DEFAULT ITEM...   ITEM: "text" or "text<TAB>detail"; VAR = index
#   ui_yesno VAR "Label" 1|0               VAR = 1 (yes) or 0 (no)
#   ui_input VAR "Label" DEFAULT [CHECK "hint"]   CHECK: a function that accepts the text
#   ui_password VAR "Label"                asked twice, never empty
#   ui_done "Label" "answer"               the folded line, for answers decided elsewhere
#
# ui_choose returns 1 when Esc is pressed and UI_BACK=1 (go back), otherwise Esc does
# nothing there.

UI_AUTO=${UI_AUTO:-0}
UI_ROWS=${UI_ROWS:-10}
UI_BACK=${UI_BACK:-0}
UI_KEY="" UI_ANSWER=""

# The widgets keep their own variables local; the answer comes back through UI_ANSWER and
# these copy it into the caller's variable (they have no locals, so whatever the caller
# called it, even "i", is the one set).
ui_choose() { _ui_choose "$@" || return 1; printf -v "$1" '%s' "$UI_ANSWER"; }
ui_yesno() { _ui_yesno "$@"; printf -v "$1" '%s' "$UI_ANSWER"; }
ui_input() { _ui_input "$@"; printf -v "$1" '%s' "$UI_ANSWER"; }
ui_password() { _ui_password "$@"; printf -v "$1" '%s' "$UI_ANSWER"; }

ui_done() {
  log "  $1: $2"
  printf '  %s%s%s  %s  %s\n' "$C_OK" "$G_OK" "$C_OFF" "$(title_fmt "$1")" "$2"
}

_ui_q() { printf '  %s?%s  %s  ' "$C_ACC" "$C_OFF" "$(title_fmt "$1")"; }

# One key into UI_KEY: up down left right enter esc backspace tab, or the character typed.
_ui_key() {
  local k rest
  IFS= read -rsn1 k </dev/tty || { UI_KEY=esc; return 0; }
  case $k in
    $'\e')
      rest=""
      IFS= read -rsn2 -t 0.05 rest </dev/tty || true
      # Longer sequences (Home, End, Page Up: "\e[5~"): swallow the rest.
      if [[ $rest =~ ^\[[0-9]$ ]]; then IFS= read -rsn1 -t 0.05 _ </dev/tty || true; fi
      case $rest in
        '[A') UI_KEY=up ;; '[B') UI_KEY=down ;; '[C') UI_KEY=right ;; '[D') UI_KEY=left ;;
        '') UI_KEY=esc ;;
        *) UI_KEY=other ;;
      esac ;;
    '') UI_KEY=enter ;;
    $'\x7f'|$'\b') UI_KEY=backspace ;;
    $'\t') UI_KEY=tab ;;
    *) UI_KEY=$k ;;
  esac
}

_ui_choose() {
  local label=$2 def=${3:-0}
  shift 3
  local items=("$@") n=$# i
  ((def >= 0 && def < n)) || def=0
  if ((UI_AUTO)); then
    printf -v UI_ANSWER '%s' "$def"
    ui_done "$label" "${items[def]%%$'\t'*}"
    return 0
  fi
  if ((!FANCY)); then   # numbered list
    local ans
    for ((i = 0; i < n; i++)); do
      printf '    %3d) %s\n' $((i + 1)) "${items[i]//$'\t'/  }"
    done
    while :; do
      read -r -p "  $label [$((def + 1))]: " ans </dev/tty || true
      [[ -z $ans ]] && ans=$((def + 1))
      if [[ $ans =~ ^[0-9]+$ ]] && ((ans >= 1 && ans <= n)); then break; fi
      echo "  Type a number from the list."
    done
    printf -v UI_ANSWER '%s' "$((ans - 1))"
    return 0
  fi

  local filter="" sel=0 top=0 drawn=0 lines w=0 t vis=() rows=$UI_ROWS searchable=0 cols dmax
  # Rows never wider than the terminal: a wrapped row would throw the redraw off.
  cols=$(stty size </dev/tty 2>/dev/null | cut -d' ' -f2)
  [[ $cols =~ ^[0-9]+$ ]] && ((cols >= 40)) || cols=80
  ((n > UI_ROWS)) && searchable=1
  # Matches where a word starts with what's typed come first ("lon": Europe/London
  # before America/Blanc-Sablon), then the rest, each in list order.
  _ui_filter() {
    local f=${filter,,} x lc front=() back=()
    vis=()
    for ((x = 0; x < n; x++)); do
      lc=${items[x],,}
      if [[ -z $f ]]; then vis+=("$x")
      elif [[ $lc == "$f"* || $lc == *[/_\ -]"$f"* ]]; then front+=("$x")
      elif [[ $lc == *"$f"* ]]; then back+=("$x")
      fi
    done
    [[ -n $f ]] && vis=("${front[@]}" "${back[@]}")
    return 0
  }
  _ui_filter
  for ((i = 0; i < ${#vis[@]}; i++)); do ((vis[i] == def)) && sel=$i; done

  printf '\e[?25l'
  while :; do
    local m=${#vis[@]}
    ((sel >= m)) && sel=$((m - 1))
    ((sel < 0)) && sel=0
    ((sel < top)) && top=$sel
    ((sel >= top + rows)) && top=$((sel - rows + 1))
    ((top > 0 && top + rows > m)) && top=$((m > rows ? m - rows : 0))
    ((drawn > 0)) && printf '\e[%dA\e[J' "$drawn"
    _ui_q "$label"
    if ((searchable)); then
      if [[ -n $filter ]]; then printf '%s%s%s %s%s%s%s' "$C_ACC" "$G_NEXT" "$C_OFF" "$filter" "$C_DIM" "$G_CURSOR" "$C_OFF"
      else printf '%stype to search%s' "$C_DIM" "$C_OFF"; fi
    fi
    printf '\n'
    lines=1
    # The text column as wide as the longest row on screen (not the whole list: one long
    # name far down would push every description off to the right).
    w=0
    for ((i = top; i < m && i < top + rows; i++)); do
      t=${items[vis[i]]%%$'\t'*}
      ((${#t} > w)) && w=${#t}
    done
    ((w > 40)) && w=40
    if ((top > 0)); then printf '       %s↑ %d more%s\n' "$C_DIM" "$top" "$C_OFF"; lines=$((lines + 1)); fi
    for ((i = top; i < m && i < top + rows; i++)); do
      local it=${items[vis[i]]} text detail=""
      text=${it%%$'\t'*}
      [[ $it == *$'\t'* ]] && detail=${it#*$'\t'}
      ((${#text} > 40)) && text="${text:0:39}$G_ELL"
      dmax=$((cols - w - 12))
      ((dmax < 0)) && dmax=0
      ((${#detail} > dmax)) && detail="${detail:0:dmax}"
      if ((i == sel)); then
        printf '     %s%s%s %s%-*s%s  %s%s%s\n' "$C_ACC" "$G_SEL" "$C_OFF" "$C_B" "$w" "$text" "$C_OFF" "$C_DIM" "$detail" "$C_OFF"
      else
        printf '       %-*s  %s%s%s\n' "$w" "$text" "$C_DIM" "$detail" "$C_OFF"
      fi
      lines=$((lines + 1))
    done
    if ((m == 0)); then printf '       %snothing matches "%s"%s\n' "$C_DIM" "$filter" "$C_OFF"; lines=$((lines + 1)); fi
    if ((top + rows < m)); then printf '       %s↓ %d more%s\n' "$C_DIM" $((m - top - rows)) "$C_OFF"; lines=$((lines + 1)); fi
    printf '     %s↑↓ choose · Enter select%s%s%s\n' "$C_DIM" \
      "$( ((searchable)) && printf ' · type to search')" "$( ((UI_BACK)) && printf ' · Esc back')" "$C_OFF"
    drawn=$((lines + 1))

    _ui_key
    case $UI_KEY in
      up) ((sel > 0)) && sel=$((sel - 1)) ;;
      down) ((sel < m - 1)) && sel=$((sel + 1)) ;;
      enter) ((m > 0)) && break ;;
      esc)
        if [[ -n $filter ]]; then filter=""; _ui_filter
        elif ((UI_BACK)); then printf '\e[%dA\e[J\e[?25h' "$drawn"; return 1; fi ;;
      backspace) if [[ -n $filter ]]; then filter=${filter%?}; _ui_filter; sel=0; top=0; fi ;;
      left|right|tab|other) ;;
      *)
        if ((searchable)); then
          filter+=$UI_KEY; _ui_filter; sel=0; top=0
        elif [[ $UI_KEY =~ ^[1-9]$ ]] && ((UI_KEY <= m)); then
          sel=$((UI_KEY - 1)); break
        elif [[ $UI_KEY = k ]]; then ((sel > 0)) && sel=$((sel - 1))
        elif [[ $UI_KEY = j ]]; then ((sel < m - 1)) && sel=$((sel + 1))
        fi ;;
    esac
  done
  printf '\e[%dA\e[J\e[?25h' "$drawn"
  printf -v UI_ANSWER '%s' "${vis[sel]}"
  ui_done "$label" "${items[vis[sel]]%%$'\t'*}"
}

_ui_yesno() {
  local label=$2 v=${3:-1}
  if ((UI_AUTO)); then
    printf -v UI_ANSWER '%s' "$v"
    ui_done "$label" "$( ((v)) && echo Yes || echo No)"
    return 0
  fi
  if ((!FANCY)); then
    local ans
    read -r -p "  $label ($( ((v)) && echo Y/n || echo y/N)): " ans </dev/tty || true
    case $ans in [yY]*) v=1 ;; [nN]*) v=0 ;; esac
    printf -v UI_ANSWER '%s' "$v"
    return 0
  fi
  printf '\e[?25l'
  while :; do
    printf '\r\e[K'
    _ui_q "$label"
    if ((v)); then
      printf '%s%s %sYes%s     %sNo%s' "$C_ACC" "$G_SEL" "$C_B" "$C_OFF" "$C_DIM" "$C_OFF"
    else
      printf '  %sYes%s   %s%s %sNo%s' "$C_DIM" "$C_OFF" "$C_ACC" "$G_SEL" "$C_B" "$C_OFF"
    fi
    printf '    %s←→ · Enter%s' "$C_DIM" "$C_OFF"
    _ui_key
    case $UI_KEY in
      left|right|tab|up|down) v=$((1 - v)) ;;
      y|Y) v=1; break ;;
      n|N) v=0; break ;;
      enter) break ;;
    esac
  done
  printf '\r\e[K\e[?25h'
  printf -v UI_ANSWER '%s' "$v"
  ui_done "$label" "$( ((v)) && echo Yes || echo No)"
}

_ui_input() {
  local label=$2 def=${3:-} check=${4:-} hint=${5:-} a errs=0
  if ((UI_AUTO)); then
    printf -v UI_ANSWER '%s' "$def"
    ui_done "$label" "${def:-$G_NONE}"
    return 0
  fi
  while :; do
    if ((FANCY)); then
      # readline needs the colour codes in its prompt marked (\001...\002), or it
      # miscounts the prompt's width and the cursor jumps while editing.
      local prompt_text
      prompt_text=$(_ui_q "$label")
      # shellcheck disable=SC2001  # a regex: ${var//} can't match the codes
      prompt_text=$(sed $'s/\e\\[[0-9;]*m/\001&\002/g' <<<"$prompt_text")
      read -r -e -i "$def" -p "$prompt_text" a </dev/tty || true
    else
      read -r -p "  $label${def:+ [$def]}: " a </dev/tty || true
      a=${a:-$def}
    fi
    if [[ -z $check ]] || "$check" "$a"; then break; fi
    [[ -n $hint ]] || hint="That doesn’t look right, try again."
    printf '     %s%s%s\n' "$C_WARN" "$hint" "$C_OFF"
    errs=$((errs + 1))
  done
  ((FANCY)) && printf '\e[%dA\e[J' $((errs * 2 + 1))
  printf -v UI_ANSWER '%s' "$a"
  ((FANCY)) && ui_done "$label" "${a:-$G_NONE}"
  return 0
}

_ui_password() {
  local label=$2 p1 p2 lines=0
  while :; do
    read -r -s -p "$(_ui_q "$label")" p1 </dev/tty || true; printf '\n'
    read -r -s -p "$(_ui_q "Again, to check")" p2 </dev/tty || true; printf '\n'
    lines=$((lines + 2))
    [[ -n $p1 && $p1 == "$p2" ]] && break
    if [[ -z $p1 ]]; then printf '     %sThe password can not be empty.%s\n' "$C_WARN" "$C_OFF"
    else printf '     %sThe two do not match, try again.%s\n' "$C_WARN" "$C_OFF"; fi
    lines=$((lines + 1))
  done
  ((FANCY)) && printf '\e[%dA\e[J' "$lines"
  printf -v UI_ANSWER '%s' "$p1"
  ((FANCY)) && ui_done "$label" "set"
  return 0
}
