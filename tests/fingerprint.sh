#!/usr/bin/env bash
# archelon-fingerprint against a fake system: a throwaway root (PAM files, a USB reader)
# and fake fprintd tools. Checks what it changes in PAM, and what it refuses.
# Run: tests/fingerprint.sh
set -uo pipefail
ARCHELON_ROOT=$(cd "$(dirname "$0")/.." && pwd)
FP=$ARCHELON_ROOT/system/usr/local/bin/archelon-fingerprint
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
FAILS=0 COUNT=0
expect() {   # expect LABEL GOT WANT
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}

# A fresh fake system: PAM files as Arch ships them, a reader on USB, fake fprintd.
fresh() {   # fresh VID PID
  rm -rf "${TMP:?}/root" "${TMP:?}/bin" "${TMP:?}/state"
  mkdir -p "$TMP/root/etc/pam.d" "$TMP/root/usr/lib/pam.d" "$TMP/root/sys/bus/usb/devices/1-4" "$TMP/bin" "$TMP/state"
  printf '#%%PAM-1.0\nauth\t\tinclude\t\tsystem-auth\naccount\t\tinclude\t\tsystem-auth\nsession\t\tinclude\t\tsystem-auth\n' \
    > "$TMP/root/etc/pam.d/sudo"
  cp "$TMP/root/etc/pam.d/sudo" "$TMP/sudo.orig"
  printf '#%%PAM-1.0\nauth       include      system-auth\naccount    include      system-auth\npassword   include      system-auth\nsession    include      system-auth\n' \
    > "$TMP/root/usr/lib/pam.d/polkit-1"
  local d=$TMP/root/sys/bus/usb/devices/1-4
  echo "$1" > "$d/idVendor"; echo "$2" > "$d/idProduct"
  echo "Fake" > "$d/manufacturer"; echo "Fingerprint Sensor" > "$d/product"

  cat > "$TMP/bin/busctl" <<'EOF'
#!/bin/sh
case "$*" in
  *GetDefaultDevice*) echo 'o "/net/reactivated/Fprint/Device/0"' ;;
  *" name") echo 's "Fake Fingerprint Sensor"' ;;
  *num-enroll-stages) echo 'i 5' ;;
esac
EOF
  cat > "$TMP/bin/fprintd-enroll" <<EOF
#!/bin/sh
for i in 1 2 3 4 5; do echo "Enroll result: enroll-stage-passed"; done
echo "Enroll result: enroll-completed"
echo "\$2" >> "$TMP/state/fingers"
EOF
  cat > "$TMP/bin/fprintd-verify" <<EOF
#!/bin/sh
if [ -e "$TMP/state/verify-fails" ]; then echo "Verify result: verify-no-match (done)"; else echo "Verify result: verify-match (done)"; fi
EOF
  cat > "$TMP/bin/fprintd-list" <<EOF
#!/bin/sh
echo "Fingerprints for user test on Fake Fingerprint Sensor (press):"
[ -f "$TMP/state/fingers" ] && sort -u "$TMP/state/fingers" | awk '{ printf " - #%d: %s\n", NR - 1, \$0 }'
exit 0
EOF
  cat > "$TMP/bin/fprintd-delete" <<EOF
#!/bin/sh
echo "\$*" >> "$TMP/state/deleted"; rm -f "$TMP/state/fingers"
EOF
  chmod +x "$TMP/bin"/*
}
fp() { env ARCHELON_FP_ROOT="$TMP/root" ARCHELON_FP_UNRELIABLE="$ARCHELON_ROOT/system/usr/share/archelon/fingerprint-unreliable" \
         ARCHELON_FP_FINGER=right-index-finger PATH="$TMP/bin:$PATH" bash "$FP" "$@" </dev/null 2>&1; }
blocks() { grep -c 'archelon-fingerprint: begin' "$1" 2>/dev/null || echo 0; }

echo "== setup on a supported reader"
fresh 27c6 609c
out=$(fp)
expect "says it's done" "$(grep -c 'Done\.' <<<"$out")" 1
expect "sudo: one block" "$(blocks "$TMP/root/etc/pam.d/sudo")" 1
expect "sudo: #%PAM-1.0 still first" "$(head -1 "$TMP/root/etc/pam.d/sudo")" "#%PAM-1.0"
expect "sudo: the block right after it, fingerprint before system-auth" \
  "$(sed -n '2p;4p;5p;6p' "$TMP/root/etc/pam.d/sudo" | awk '{print $NF}' | paste -sd' ')" \
  "this) timeout=10 end system-auth"
expect "sudo: the lid check skips exactly pam_fprintd" \
  "$(grep -A1 'pam_exec' "$TMP/root/etc/pam.d/sudo" | awk '{print $2, $3}' | paste -sd' ')" \
  "[success=1 default=ignore] sufficient pam_fprintd.so"
expect "polkit: an /etc override of the packaged file" "$(grep -c 'archelon-fingerprint: created this file' "$TMP/root/etc/pam.d/polkit-1")" 1
expect "polkit: keeps the packaged lines" "$(grep -c 'include      system-auth' "$TMP/root/etc/pam.d/polkit-1")" 4
expect "polkit: one #%PAM-1.0, first" "$(grep -c '^#%PAM' "$TMP/root/etc/pam.d/polkit-1") $(head -1 "$TMP/root/etc/pam.d/polkit-1")" "1 #%PAM-1.0"
expect "status says where it's used" "$(fp status | grep -c 'sudo, password dialogs, lock screen')" 1

echo "== again: nothing changes"
out=$(fp)
expect "says it's set up already" "$(grep -c 'Set up already' <<<"$out")" 1
expect "still one block in sudo" "$(blocks "$TMP/root/etc/pam.d/sudo")" 1

echo "== add another finger: no second block"
ARCHELON_FP_FINGER=left-index-finger fp add >/dev/null
expect "one block in sudo" "$(blocks "$TMP/root/etc/pam.d/sudo")" 1
expect "one block in polkit" "$(blocks "$TMP/root/etc/pam.d/polkit-1")" 1

echo "== off"
fp off >/dev/null
expect "sudo exactly as before" "$(cmp -s "$TMP/root/etc/pam.d/sudo" "$TMP/sudo.orig" && echo same)" same
expect "polkit override gone" "$( [[ -e $TMP/root/etc/pam.d/polkit-1 ]] && echo there || echo gone)" gone
expect "prints deleted" "$( [[ -s $TMP/state/deleted ]] && echo yes)" yes

echo "== a sensor on the unreliable list"
fresh 04f3 0c4f
out=$(fp); st=$?
expect "refused" "$st" 1
expect "and says why" "$(grep -c "isn't reliable enough" <<<"$out")" 1
expect "sudo untouched" "$(cmp -s "$TMP/root/etc/pam.d/sudo" "$TMP/sudo.orig" && echo same)" same
expect "no polkit override" "$( [[ -e $TMP/root/etc/pam.d/polkit-1 ]] && echo there || echo none)" none

echo "== the check after enrolling fails"
fresh 27c6 609c
touch "$TMP/state/verify-fails"
out=$(fp); st=$?
expect "stops" "$st" 1
expect "sudo untouched" "$(cmp -s "$TMP/root/etc/pam.d/sudo" "$TMP/sudo.orig" && echo same)" same
expect "the print it couldn't recognise is deleted" "$(grep -c right-index-finger "$TMP/state/deleted" 2>/dev/null)" 1

echo "== offer (the login notification)"
fresh 27c6 609c
fp offer >/dev/null; expect "a supported reader, not set up: offered" "$?" 0
fp >/dev/null; fp offer >/dev/null; expect "set up already: not offered" "$?" 1
fresh 04f3 0c4f
fp offer >/dev/null; expect "an unreliable sensor: not offered" "$?" 1
rm -rf "$TMP/root/sys/bus/usb/devices/1-4"
fp offer >/dev/null; expect "no reader: not offered" "$?" 1

echo "== no reader"
fresh 27c6 609c
rm -rf "$TMP/root/sys/bus/usb/devices/1-4"
printf '#!/bin/sh\nexit 1\n' > "$TMP/bin/busctl"
out=$(fp); st=$?
expect "stops with 'no fingerprint reader'" "$st $(grep -c 'no fingerprint reader' <<<"$out")" "1 1"

echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
