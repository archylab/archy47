# shellcheck shell=bash
# Wi-Fi picker for the installer, in Archelon's own look (instead of nmtui's blue dialog).
# Scans with NetworkManager and lists networks strongest first; pick one with the arrow
# keys (or its number), type the password, and you're connected. Needs lib/common.sh.
# Connecting goes through sudo: polkit asks for an admin to add a system connection.
#
#   wifi_pick ["heading"]    0 once connected, 1 if skipped or there's no Wi-Fi to pick from.

WIFI_DEV="" WIFI_CHOICE="" WIFI_DRAWN=0 WIFI_ERR=""
WIFI_SSIDS=() WIFI_SIGNAL=() WIFI_SECURE=()

_wifi_nmcli() { if [[ $EUID -eq 0 ]]; then nmcli "$@"; else sudo nmcli "$@"; fi; }
_wifi_root() { if [[ $EUID -eq 0 ]]; then "$@"; else sudo "$@"; fi; }

# Fill WIFI_SSIDS/WIFI_SIGNAL/WIFI_SECURE: one entry per name (its strongest access point),
# strongest first. Hidden networks (no name) are left out; "h" joins one by name.
_wifi_scan() {
  local line ssid sig sec i j n t bs=$'\\'
  local -A best=() security=()
  WIFI_SSIDS=() WIFI_SIGNAL=() WIFI_SECURE=()
  while IFS= read -r line; do
    # nmcli -t escapes ':' as '\:' and '\' as '\\'; split on the real colons only.
    line=${line//"$bs$bs"/$'\x1e'}
    line=${line//"$bs:"/$'\x1f'}
    IFS=: read -r ssid sig sec <<<"$line"
    ssid=${ssid//$'\x1f'/:}
    ssid=${ssid//$'\x1e'/"$bs"}
    [[ -n $ssid && $sig =~ ^[0-9]+$ ]] || continue
    if [[ -z ${best[$ssid]:-} ]]; then WIFI_SSIDS+=("$ssid"); best[$ssid]=-1; fi
    if ((sig > best[$ssid])); then
      best[$ssid]=$sig
      if [[ -z $sec || $sec = -- ]]; then security[$ssid]=open; else security[$ssid]=$sec; fi
    fi
  done < <(nmcli -t -e yes -f SSID,SIGNAL,SECURITY device wifi list ifname "$WIFI_DEV" --rescan yes 2>/dev/null || true)
  n=${#WIFI_SSIDS[@]}
  for ((i = 0; i < n; i++)); do
    WIFI_SIGNAL[i]=${best[${WIFI_SSIDS[i]}]}
    WIFI_SECURE[i]=${security[${WIFI_SSIDS[i]}]}
  done
  # Strongest first (a few dozen networks at most: insertion sort is plenty).
  for ((i = 1; i < n; i++)); do
    for ((j = i; j > 0 && WIFI_SIGNAL[j] > WIFI_SIGNAL[j - 1]; j--)); do
      t=${WIFI_SSIDS[j]}; WIFI_SSIDS[j]=${WIFI_SSIDS[j - 1]}; WIFI_SSIDS[j - 1]=$t
      t=${WIFI_SIGNAL[j]}; WIFI_SIGNAL[j]=${WIFI_SIGNAL[j - 1]}; WIFI_SIGNAL[j - 1]=$t
      t=${WIFI_SECURE[j]}; WIFI_SECURE[j]=${WIFI_SECURE[j - 1]}; WIFI_SECURE[j - 1]=$t
    done
  done
  return 0
}

_wifi_bars() {   # four signal bars, the unlit ones dimmed
  local s=$1 lit=1 b="" i ch=("${G_BARS[@]}")
  if ((s >= 75)); then lit=4; elif ((s >= 55)); then lit=3; elif ((s >= 30)); then lit=2; fi
  for i in 0 1 2 3; do
    if ((i < lit)); then b+="${C_OK}${ch[i]}"; else b+="${C_DIM}${ch[i]}"; fi
  done
  printf '%s%s' "$b" "$C_OFF"
}

# Draw the list over the previous one, row $1 highlighted.
_wifi_draw() {
  local sel=$1 i n=${#WIFI_SSIDS[@]} name lock
  if ((WIFI_DRAWN > 0)); then printf '\e[%dA\e[J' "$WIFI_DRAWN"; fi
  WIFI_DRAWN=0
  if ((n == 0)); then
    printf '     %sNo networks found.%s\n' "$C_DIM" "$C_OFF"
    WIFI_DRAWN=1
  fi
  for ((i = 0; i < n && i < 12; i++)); do
    name=${WIFI_SSIDS[i]}
    if ((${#name} > 32)); then name="${name:0:31}$G_ELL"; fi
    if [[ ${WIFI_SECURE[i]} = open ]]; then lock="${C_WARN}open${C_OFF}"; else lock="${C_DIM}secured${C_OFF}"; fi
    if ((i == sel)); then
      printf '   %s%s%s %s  %s%-32s%s  %s\n' "$C_ACC" "$G_SEL" "$C_OFF" "$(_wifi_bars "${WIFI_SIGNAL[i]}")" "$C_B" "$name" "$C_OFF" "$lock"
    else
      printf '     %s  %-32s  %s\n' "$(_wifi_bars "${WIFI_SIGNAL[i]}")" "$name" "$lock"
    fi
    WIFI_DRAWN=$((WIFI_DRAWN + 1))
  done
  printf '\n     %s↑↓ choose · Enter connect · r scan again · h hidden network · Esc skip%s\n' "$C_DIM" "$C_OFF"
  WIFI_DRAWN=$((WIFI_DRAWN + 2))
}

# Let the user pick: WIFI_CHOICE becomes a list index, "rescan", "hidden", or "" (skip).
_wifi_choose() {
  local sel=0 k rest n i ans
  WIFI_CHOICE="" WIFI_DRAWN=0
  n=${#WIFI_SSIDS[@]}
  if ((n > 12)); then n=12; fi
  if ((!FANCY)); then   # plain terminal: a numbered list
    for ((i = 0; i < n; i++)); do
      printf '     %2d) %-32s %3s%%  %s\n' $((i + 1)) "${WIFI_SSIDS[i]}" "${WIFI_SIGNAL[i]}" "${WIFI_SECURE[i]}"
    done
    prompt ans "Network number, h for a hidden one, r to scan again, Enter to skip:"
    case $ans in
      h|H) WIFI_CHOICE=hidden ;;
      r|R) WIFI_CHOICE=rescan ;;
      *) if [[ $ans =~ ^[0-9]+$ ]] && ((ans >= 1 && ans <= n)); then WIFI_CHOICE=$((ans - 1)); fi ;;
    esac
    return 0
  fi
  printf '\e[?25l'   # no cursor while choosing
  while true; do
    _wifi_draw "$sel"
    IFS= read -rsn1 k </dev/tty || k=q
    case $k in
      $'\e')
        rest=""
        IFS= read -rsn2 -t 0.05 rest </dev/tty || true
        case $rest in
          '[A') if ((sel > 0)); then sel=$((sel - 1)); fi ;;
          '[B') if ((sel < n - 1)); then sel=$((sel + 1)); fi ;;
          '') break ;;   # Esc on its own: skip
        esac ;;
      k) if ((sel > 0)); then sel=$((sel - 1)); fi ;;
      j) if ((sel < n - 1)); then sel=$((sel + 1)); fi ;;
      [1-9]) if ((k <= n)); then WIFI_CHOICE=$((k - 1)); break; fi ;;
      '') if ((n > 0)); then WIFI_CHOICE=$sel; break; fi ;;
      r|R) WIFI_CHOICE=rescan; break ;;
      h|H) WIFI_CHOICE=hidden; break ;;
      q|Q) break ;;
    esac
  done
  printf '\e[%dA\e[J\e[?25h' "$WIFI_DRAWN"
  WIFI_DRAWN=0
}

# A value for a NetworkManager keyfile (GKeyFile escapes: \\ \n \t \r, leading space).
_wifi_kf() {
  local v=$1
  v=${v//\\/\\\\}; v=${v//$'\n'/\\n}; v=${v//$'\t'/\\t}; v=${v//$'\r'/\\r}
  [[ $v == " "* ]] && v="\\s${v:1}"
  printf '%s' "$v"
}

# Save a secured network as a NetworkManager profile and bring it up. The password goes
# through stdin into the profile file (root-only, mode 600), never on a command line:
# sudo logs command lines to the journal, and ps shows them to every user.
#   _wifi_secured SSID SECURITY PASSWORD   (SECURITY: as nmcli lists it, or "hidden")
# Sets WIFI_ERR on failure.
_wifi_secured() {
  local ssid=$1 sec=$2 pw=$3 uuid file mgmt hidden=false secret
  uuid=$(cat /proc/sys/kernel/random/uuid)
  file=/etc/NetworkManager/system-connections/archelon-$uuid.nmconnection
  [[ $sec = hidden ]] && hidden=true
  # WPA3-only networks use SAE; WPA2 and mixed WPA2/WPA3 ones a pre-shared key; WEP
  # (old routers) a static key. A hidden network's type isn't known: WPA2, the usual.
  if [[ $sec == *WPA3* && $sec != *WPA2* && $sec != *WPA1* ]]; then
    mgmt=sae secret="psk=$(_wifi_kf "$pw")"
  elif [[ $sec == *WEP* ]]; then
    mgmt=none secret=$'wep-key-type=1\nwep-key0='"$(_wifi_kf "$pw")"
  else
    mgmt=wpa-psk secret="psk=$(_wifi_kf "$pw")"
  fi
  if ! printf '[connection]\nid=%s\nuuid=%s\ntype=wifi\ninterface-name=%s\n\n[wifi]\nmode=infrastructure\nssid=%s\nhidden=%s\n\n[wifi-security]\nkey-mgmt=%s\n%s\n\n[ipv4]\nmethod=auto\n\n[ipv6]\nmethod=auto\n' \
      "$(_wifi_kf "$ssid")" "$uuid" "$WIFI_DEV" "$(_wifi_kf "$ssid")" "$hidden" "$mgmt" "$secret" \
      | _wifi_root install -m600 -o root -g root /dev/stdin "$file"; then
    WIFI_ERR="couldn't save the network"
    return 1
  fi
  if WIFI_ERR=$(_wifi_nmcli connection load "$file" 2>&1) \
    && WIFI_ERR=$(_wifi_nmcli --wait 40 connection up uuid "$uuid" 2>&1); then
    return 0
  fi
  # Didn't join (most often the password): no half-made profile left behind.
  _wifi_nmcli connection delete uuid "$uuid" >/dev/null 2>&1 || true
  _wifi_root rm -f "$file" 2>/dev/null || true
  return 1
}

# Join network $1; $2 is "open", its security ("WPA2", "WPA3"...), or "hidden".
_wifi_connect() {
  local ssid=$1 sec=$2 pw="" tries=0 extra=""
  WIFI_ERR=""
  [[ $sec = hidden ]] && extra=", or if it has none"
  if [[ $sec == *802.1X* ]]; then
    warn "$ssid uses a work or school login (802.1X): set it up from the Wi-Fi menu in the bar, then run the installer again."
    return 1
  fi
  while ((tries < 3)); do
    tries=$((tries + 1))
    pw=""
    if [[ $sec != open ]]; then
      spin_stop
      read -rsp "$(printf '  %s?%s  Password for %s%s%s (Enter to go back%s): ' \
        "$C_ACC" "$C_OFF" "$C_B" "$ssid" "$C_OFF" "$extra")" pw </dev/tty || true
      printf '\n'
      if [[ -z $pw && $sec != hidden ]]; then return 1; fi
    fi
    ((FANCY)) && spin_start "$(title_fmt "")  ${C_DIM}connecting to $ssid$C_OFF"
    local joined=0
    if [[ -n $pw ]]; then
      _wifi_secured "$ssid" "$sec" "$pw" && joined=1
    else
      # Open network (no secret, so nothing to keep off the command line).
      local args=(device wifi connect "$ssid" ifname "$WIFI_DEV")
      [[ $sec = hidden ]] && args+=(hidden yes)
      if WIFI_ERR=$(_wifi_nmcli --wait 40 "${args[@]}" 2>&1); then joined=1
      else _wifi_nmcli connection delete id "$ssid" >/dev/null 2>&1 || true; fi
    fi
    pw=""
    spin_stop
    if ((joined)); then
      log "  connected to $ssid"
      printf '  %s%s%s  %s  %sconnected to %s%s\n' "$C_OK" "$G_OK" "$C_OFF" "$(title_fmt "")" "$C_DIM" "$ssid" "$C_OFF"
      return 0
    fi
    log "nmcli: $WIFI_ERR"
    if [[ $sec = open ]]; then warn "couldn't join $ssid: ${WIFI_ERR##*Error: }"; return 1; fi
    case $WIFI_ERR in
      *[Ss]ecrets*|*[Pp]assword*|*802-11-wireless-security*|*"Timeout"*|*"timed out"*) warn "that password didn't work for $ssid" ;;
      *) warn "couldn't join $ssid: ${WIFI_ERR##*Error: }" ;;
    esac
  done
  return 1
}

wifi_pick() {
  has_cmd nmcli || return 1
  systemctl is-active --quiet NetworkManager.service || return 1
  WIFI_DEV=$(nmcli -t -f DEVICE,TYPE device status 2>/dev/null | awk -F: '$2 == "wifi" {print $1; exit}')
  [[ -n $WIFI_DEV ]] || return 1
  [[ $(nmcli radio wifi 2>/dev/null) = enabled ]] || _wifi_nmcli radio wifi on >/dev/null 2>&1 || true

  spin_stop
  printf '\n  %s?%s  %s\n\n' "$C_ACC" "$C_OFF" "${1:-${C_B}No internet yet.${C_OFF} Choose your Wi-Fi network:}"
  local ssid
  while true; do
    ((FANCY)) && printf '     %sLooking for networks...%s' "$C_DIM" "$C_OFF"
    _wifi_scan
    ((FANCY)) && printf '%s' "$CLR"
    _wifi_choose
    case $WIFI_CHOICE in
      rescan) continue ;;
      '') return 1 ;;
      hidden)
        prompt ssid "The hidden network's name (Enter to go back):"
        spin_stop
        if [[ -n $ssid ]] && _wifi_connect "$ssid" hidden; then return 0; fi ;;
      *) if _wifi_connect "${WIFI_SSIDS[WIFI_CHOICE]}" "${WIFI_SECURE[WIFI_CHOICE]}"; then return 0; fi ;;
    esac
    printf '\n'
  done
}
