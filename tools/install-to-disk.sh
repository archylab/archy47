#!/usr/bin/env bash
# Clean-install Archelon onto another disk, carrying your data over from this system.
#
# Typical use: you run Linux from a USB SSD and want a fresh Archelon on the laptop's
# internal drive, with your files, keys and logins. Run it from the system you have now:
#
#   sudo tools/install-to-disk.sh /dev/nvme0n1
#
# 1. Erases the disk: 1 GiB EFI partition + ext4 for the rest.
# 2. Installs a minimal Arch: your user (same password), locale, keyboard, time zone,
#    saved Wi-Fi networks, systemd-boot.
# 3. Copies your home data (CARRY below): keys, git and app logins, projects, documents.
# 4. On first login the Archelon installer starts by itself, then offers a restart.
#
# The running system is not changed. Needs UEFI.
set -Eeuo pipefail

ARCHELON_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib/common.sh
source "$ARCHELON_ROOT/lib/common.sh"

DISK=${1:-}
MNT=/mnt/archelon-install
USER_NAME=${SUDO_USER:-}
# Home paths to carry over, relative to the home folder. Missing ones are skipped.
CARRY=(
  .ssh .gnupg .gitconfig .config/gh .config/glab-cli
  .claude .claude.json .codex .grok .gemini
  .local/share/claude .local/bin .local/share/applications .local/share/icons
  .mozilla .config/mozilla ubuntu-rescue
  Developer Applications Documents Pictures Downloads Music Videos Desktop
  .bash_history .bashrc .bash_profile
)
BASE_PKGS=(base linux linux-firmware sudo git curl rsync python networkmanager nano
  man-db bash-completion)

[[ $EUID -eq 0 ]] || die "run with sudo"
[[ -n $DISK ]] || die "usage: sudo $0 /dev/<disk>   (see lsblk)"
[[ -n $USER_NAME && $USER_NAME != root ]] || die "run it with sudo from your own account"
[[ -b $DISK && $(lsblk -dno TYPE "$DISK") = disk ]] || die "$DISK is not a whole disk"
[[ -d /sys/firmware/efi ]] || die "not booted in UEFI mode"
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
USER_UID=$(id -u "$USER_NAME")

banner
step "Safety checks"
for p in "$(findmnt -no SOURCE /)" "$(findmnt -no SOURCE /boot || true)" "$(findmnt -no SOURCE /home || true)"; do
  [[ -n $p ]] || continue
  [[ $(lsblk -no PKNAME "$p" 2>/dev/null) = "${DISK##*/}" ]] && die "$DISK holds the running system ($p)"
done
total=0
for c in "${CARRY[@]}"; do
  [[ -e $USER_HOME/$c ]] && total=$((total + $(du -sb "$USER_HOME/$c" 2>/dev/null | cut -f1)))
done
size=$(lsblk -bdno SIZE "$DISK")
(( size > total + 20 * 1024 ** 3 )) || die "$DISK is too small for your data ($((total / 1024 ** 3)) GiB) plus the system"
ok "$(lsblk -dno MODEL,SIZE "$DISK" | sed 's/  */ /g') · $((total / 1024 ** 3)) GiB of your data to carry"
spin_stop
printf '\n     %sEverything on %s will be erased.%s Your current system is not touched.\n\n' "$C_B" "$DISK" "$C_OFF"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "$DISK" | sed 's/^/     /'
printf '\n'
confirmed=0
for _ in 1 2 3; do
  prompt ans "Type ${C_B}${DISK##*/}${C_OFF} and press Enter to erase it and install Archelon:"
  ans=${ans//[[:space:]]/}; ans=${ans#/dev/}
  if [[ $ans = "${DISK##*/}" ]]; then confirmed=1; break; fi
  [[ -z $ans ]] && printf '     Nothing typed.\n' || printf '     "%s" is not %s.\n' "$ans" "${DISK##*/}"
done
((confirmed)) || die "not confirmed, nothing changed"

step "Disk"
for p in $(lsblk -lnpo NAME "$DISK" | tail -n +2); do umount -q "$p" 2>/dev/null || true; done
grep -q "^$DISK" <<<"$(findmnt -rno SOURCE)" && die "a partition of $DISK is still mounted"
run pacman -S --needed --noconfirm arch-install-scripts gptfdisk dosfstools e2fsprogs
run wipefs -af "$DISK"
run sgdisk --zap-all "$DISK"
run sgdisk -n1:0:+1G -t1:EF00 -c1:EFI -n2:0:0 -t2:8304 -c2:archelon "$DISK"
run partprobe "$DISK"; udevadm settle
mapfile -t parts < <(lsblk -lnpo NAME "$DISK" | tail -n +2)
ESP=${parts[0]} ROOT=${parts[1]}
run mkfs.fat -F32 -n ARCHELONEFI "$ESP"
run mkfs.ext4 -F -L archelon "$ROOT"
mkdir -p "$MNT"
mount "$ROOT" "$MNT"
mkdir -p "$MNT/boot"
mount -o fmask=0077,dmask=0077 "$ESP" "$MNT/boot"
trap 'spin_stop; umount -R "$MNT" 2>/dev/null || true' EXIT
ok "partitioned and formatted"

step "Arch Linux"
ucode=()
grep -q GenuineIntel /proc/cpuinfo && ucode=(intel-ucode)
grep -q AuthenticAMD /proc/cpuinfo && ucode=(amd-ucode)
# -c: use this system's package cache, so already-downloaded packages aren't fetched again.
run pacstrap -K -c "$MNT" "${BASE_PKGS[@]}" "${ucode[@]}"
genfstab -U "$MNT" >> "$MNT/etc/fstab"
for f in /etc/locale.gen /etc/locale.conf /etc/vconsole.conf /etc/pacman.d/mirrorlist /etc/pacman.conf; do
  [[ -f $f ]] && cp -a "$f" "$MNT$f"
done
ln -sf "$(readlink /etc/localtime)" "$MNT/etc/localtime"
echo archelon > "$MNT/etc/hostname"
printf '127.0.0.1 localhost\n::1       localhost\n127.0.1.1 archelon.localdomain archelon\n' > "$MNT/etc/hosts"
run arch-chroot "$MNT" locale-gen
# pacstrap's keyring setup leaves gpg-agent running inside the new system; stop it so
# the disk can be unmounted at the end.
arch-chroot "$MNT" gpgconf --homedir /etc/pacman.d/gnupg --kill all >/dev/null 2>&1 || true
ok "base system, $(date +%Z) time, $(sed -n 's/^LANG=//p' /etc/locale.conf 2>/dev/null)"

step "Your account"
run arch-chroot "$MNT" useradd -m -u "$USER_UID" -G wheel,video,input,audio -s /bin/bash "$USER_NAME"
# Same password as on this system.
hash=$(getent shadow "$USER_NAME" | cut -d: -f2)
[[ -n $hash && $hash != '!'* && $hash != '*' ]] && echo "$USER_NAME:$hash" | arch-chroot "$MNT" chpasswd -e
echo '%wheel ALL=(ALL:ALL) ALL' > "$MNT/etc/sudoers.d/10-wheel"; chmod 440 "$MNT/etc/sudoers.d/10-wheel"
arch-chroot "$MNT" passwd -l root >/dev/null
# Saved Wi-Fi and network connections, so the first boot is online.
if [[ -d /etc/NetworkManager/system-connections ]]; then
  mkdir -p "$MNT/etc/NetworkManager/system-connections"
  cp -a /etc/NetworkManager/system-connections/. "$MNT/etc/NetworkManager/system-connections/"
fi
run arch-chroot "$MNT" systemctl enable NetworkManager.service systemd-timesyncd.service fstrim.timer
ok "$USER_NAME, same password, Wi-Fi networks"

step "Boot loader"
run arch-chroot "$MNT" bootctl install
root_uuid=$(blkid -s UUID -o value "$ROOT")
initrd_ucode=""
[[ ${#ucode[@]} -gt 0 ]] && initrd_ucode="initrd  /${ucode[0]}.img"
printf 'default archelon.conf\ntimeout 0\nconsole-mode max\neditor no\n' > "$MNT/boot/loader/loader.conf"
cat > "$MNT/boot/loader/entries/archelon.conf" <<EOF
title   Archelon
linux   /vmlinuz-linux
${initrd_ucode}
initrd  /initramfs-linux.img
options root=UUID=$root_uuid rw quiet loglevel=3
EOF
cat > "$MNT/boot/loader/entries/archelon-recovery.conf" <<EOF
title   Archelon (recovery)
linux   /vmlinuz-linux
${initrd_ucode}
initrd  /initramfs-linux-fallback.img
options root=UUID=$root_uuid rw
EOF
sed -i '/^$/d' "$MNT"/boot/loader/entries/*.conf
run arch-chroot "$MNT" mkinitcpio -P
ok "systemd-boot"

step "Your files"
home=$MNT/home/$USER_NAME
n=0
for c in "${CARRY[@]}"; do
  src=$USER_HOME/$c
  [[ -e $src ]] || continue
  mkdir -p "$(dirname "$home/$c")"
  if [[ -d $src ]]; then
    run rsync -aHAX --exclude='.cache/' --exclude='node_modules/.cache/' "$src/" "$home/$c/"
  else
    run rsync -aHAX "$src" "$home/$c"
  fi
  n=$((n + 1))
done
chown -R "$USER_UID:$(id -g "$USER_NAME")" "$home"
ok "$n items, $((total / 1024 ** 3)) GiB"

step "First login"
repo=$home/Developer/archelon-linux
if [[ ! -x $repo/install.sh ]]; then
  run rsync -a --exclude=.git "$ARCHELON_ROOT/" "$repo/"
  chown -R "$USER_UID:$(id -g "$USER_NAME")" "$repo"
fi
# Start the Archelon installer the first time you log in on the new system.
cat >> "$home/.bash_profile" <<'EOF'

# Archelon first boot: run the installer once (added by tools/install-to-disk.sh).
# The marker stays until the installer succeeds, so a failed run is retried next login.
if [[ -f ~/.archelon-first-boot && $(tty) == /dev/tty1 ]]; then
  if ~/Developer/archelon-linux/install.sh; then
    rm -f ~/.archelon-first-boot
  else
    echo "Archelon install didn't finish. Log out and back in to retry, or run ~/Developer/archelon-linux/install.sh"
  fi
fi
EOF
touch "$home/.archelon-first-boot"
chown "$USER_UID:$(id -g "$USER_NAME")" "$home/.bash_profile" "$home/.archelon-first-boot"
ok "the Archelon installer starts when you log in"

sync
if ! umount -R "$MNT" 2>/dev/null; then
  # Anything still running from inside the new system (key helpers) holds it open.
  fuser -km "$MNT" >/dev/null 2>&1 || true
  sleep 1
  umount -R "$MNT"
fi
trap - EXIT
printf '\n  %s%sDone.%s Restart and boot from %s (pick it in the firmware boot menu if needed).\n' "$C_ACC" "$C_B" "$C_OFF" "$DISK"
printf '  Log in as %s with your usual password; Archelon then installs itself (about 3 minutes).\n\n' "$USER_NAME"
