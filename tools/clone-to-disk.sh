#!/usr/bin/env bash
# Copy the running Predarch/Arch system onto another disk and make it bootable.
#
# Typical use: you run Predarch from a USB SSD and want it on the laptop's
# internal drive. The running system is not modified.
#
#   sudo tools/clone-to-disk.sh /dev/nvme0n1
#
# THE TARGET DISK IS ERASED COMPLETELY. Layout: 1 GiB EFI system partition +
# ext4 root on the rest. Needs UEFI and systemd-boot on the running system.
set -Eeuo pipefail

PREDARCH_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib/common.sh
source "$PREDARCH_ROOT/lib/common.sh"

DISK=${1:-}
MNT=/mnt/predarch-clone
ESP_SIZE=1G

[[ $EUID -eq 0 ]] || die "run with sudo"
[[ -n $DISK ]] || die "usage: sudo $0 /dev/<disk>   (see lsblk)"
[[ -b $DISK && $(lsblk -dno TYPE "$DISK") = disk ]] || die "$DISK is not a whole disk"
[[ -d /sys/firmware/efi ]] || die "not booted in UEFI mode"
bootctl is-installed >/dev/null 2>&1 || die "the running system doesn't use systemd-boot"

step "Safety checks"
src_root=$(findmnt -no SOURCE /)
src_boot=$(findmnt -no SOURCE /boot || true)
for p in "$src_root" "$src_boot"; do
  [[ -n $p ]] || continue
  [[ $(lsblk -no PKNAME "$p") = "${DISK##*/}" ]] && die "$DISK holds the running system ($p); refusing"
done
old_uuid=$(findmnt -no UUID /)
old_partuuid=$(lsblk -no PARTUUID "$src_root")
info "Copying from: $src_root (UUID $old_uuid)"
info "Erasing:      $DISK  $(lsblk -dno MODEL,SIZE "$DISK" | sed 's/  */ /g')"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"

used=$(df --output=used -B1 / | tail -1)
size=$(lsblk -bdno SIZE "$DISK")
(( size > used + 2 * 1024 ** 3 )) || die "$DISK is too small for this system ($((used / 1024 ** 3)) GiB used)"

name=${DISK##*/}
read -rp $'\n'"Everything on $DISK will be destroyed. Type the disk name ($name) to continue: " ans
[[ $ans = "$name" ]] || die "cancelled, nothing changed"

step "Tools"
pacman -S --needed --noconfirm rsync gptfdisk arch-install-scripts dosfstools e2fsprogs

step "Partitioning $DISK"
for p in $(lsblk -lnpo NAME "$DISK" | tail -n +2); do umount -q "$p" 2>/dev/null || true; done
if grep -q "^$DISK" <<<"$(findmnt -rno SOURCE)"; then die "a partition of $DISK is still mounted"; fi
wipefs -af "$DISK"
sgdisk --zap-all "$DISK"
sgdisk -n1:0:+$ESP_SIZE -t1:EF00 -c1:EFI -n2:0:0 -t2:8304 -c2:predarch "$DISK"
partprobe "$DISK"; udevadm settle
mapfile -t parts < <(lsblk -lnpo NAME "$DISK" | tail -n +2)
esp=${parts[0]} root=${parts[1]}
mkfs.fat -F32 -n PREDARCH_ESP "$esp"
mkfs.ext4 -F -L predarch "$root"
new_uuid=$(blkid -s UUID -o value "$root")
new_partuuid=$(blkid -s PARTUUID -o value "$root")

step "Copying the system"
mkdir -p "$MNT"
mount "$root" "$MNT"
mkdir -p "$MNT/boot"
mount -o fmask=0077,dmask=0077 "$esp" "$MNT/boot"
trap 'umount -R "$MNT" 2>/dev/null || true' EXIT
rsync -aAXH --numeric-ids --info=progress2 \
  --exclude='/dev/*' --exclude='/proc/*' --exclude='/sys/*' --exclude='/tmp/*' \
  --exclude='/run/*' --exclude='/mnt/*' --exclude='/media/*' --exclude='/lost+found' \
  --exclude='/boot/*' --exclude='/var/cache/pacman/pkg/*' --exclude='/swapfile' \
  / "$MNT/"
rsync -rtH --info=progress2 /boot/ "$MNT/boot/"

step "fstab"
cp "$MNT/etc/fstab" "$MNT/etc/fstab.pre-clone"
{
  echo "# Written by Predarch clone-to-disk.sh on $(date -I). Previous: fstab.pre-clone"
  genfstab -U "$MNT" | grep -v '^[[:space:]]*$'
} > "$MNT/etc/fstab"
cat "$MNT/etc/fstab"

step "Boot entries"
for f in "$MNT"/boot/loader/entries/*.conf "$MNT/etc/kernel/cmdline"; do
  [[ -f $f ]] || continue
  sed -i -e "s/$old_uuid/$new_uuid/g" -e "s/$old_partuuid/$new_partuuid/g" "$f"
  info "updated ${f#"$MNT"}"
done
grep -q "$new_uuid" "$MNT"/boot/loader/entries/*.conf \
  || die "no boot entry points at the new root; fix $MNT/boot/loader/entries by hand"

step "initramfs"
# Make sure the target's storage driver is built in, whatever autodetect saw.
case $name in
  nvme*) mod=nvme ;;
  sd*)   [[ $(lsblk -dno TRAN "$DISK") = usb ]] && mod="xhci_pci uas usb_storage" || mod=ahci ;;
  *)     mod="" ;;
esac
if [[ -n $mod ]]; then
  printf '# Added by clone-to-disk.sh: driver for the disk this system boots from.\nMODULES+=(%s)\n' "$mod" \
    > "$MNT/etc/mkinitcpio.conf.d/predarch-boot-disk.conf"
fi
arch-chroot "$MNT" mkinitcpio -P

step "Bootloader"
arch-chroot "$MNT" bootctl install
efibootmgr | sed -n '1,/^Boot[0-9A-F]\{4\}/p' | head -5

sync
umount -R "$MNT"
trap - EXIT
ok "Done. Shut down, remove the source disk if it's removable, and boot from $DISK."
info "The source system is unchanged and still boots."
