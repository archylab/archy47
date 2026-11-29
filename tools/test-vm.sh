#!/usr/bin/env bash
# Test Predarch in a throwaway QEMU/KVM virtual machine.
#
#   tools/test-vm.sh install   fresh Arch VM, copy this repo in, run ./install.sh
#   tools/test-vm.sh gui       boot the VM with a window (after install)
#   tools/test-vm.sh ssh       shell into the running VM
#   tools/test-vm.sh stop      power the VM off
#   tools/test-vm.sh reset     delete the VM disk (the downloaded image is kept)
#
# Needs: qemu-desktop edk2-ovmf (no root). Uses Arch's official cloud image,
# checksum-verified, as a read-only base; the VM writes to its own overlay disk.
set -Eeuo pipefail

PREDARCH_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib/common.sh
source "$PREDARCH_ROOT/lib/common.sh"

VM_DIR=${PREDARCH_VM_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/predarch-vm}
IMAGE_URL=https://geo.mirror.pkgbuild.com/images/latest/Arch-Linux-x86_64-cloudimg.qcow2
BASE=$VM_DIR/arch-cloudimg.qcow2
DISK=$VM_DIR/predarch-test.qcow2
VARS=$VM_DIR/efivars.fd
KEY=$VM_DIR/id_ed25519
PIDFILE=$VM_DIR/qemu.pid
SSH_PORT=${PREDARCH_VM_SSH_PORT:-2222}
SEED_PORT=${PREDARCH_VM_SEED_PORT:-8517}
RAM=${RAM:-6G}
CPUS=${CPUS:-6}
OVMF_CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd
OVMF_VARS=/usr/share/edk2/x64/OVMF_VARS.4m.fd

ssh_vm() {
  ssh -q -i "$KEY" -p "$SSH_PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=5 -o LogLevel=ERROR predarch@127.0.0.1 "$@"
}

need() {
  has_cmd qemu-system-x86_64 || die "QEMU missing: sudo pacman -S qemu-desktop edk2-ovmf"
  [[ -f $OVMF_CODE ]] || die "UEFI firmware missing: sudo pacman -S edk2-ovmf"
  [[ -w /dev/kvm ]] || die "/dev/kvm isn't usable: add yourself to the kvm group"
  mkdir -p "$VM_DIR"
}

running() { [[ -f $PIDFILE ]] && kill -0 "$(<"$PIDFILE")" 2>/dev/null; }

fetch_image() {
  local sum
  if [[ ! -f $BASE ]]; then
    step "Downloading the Arch cloud image"
    curl -fL --progress-bar -o "$BASE.part" "$IMAGE_URL"
    sum=$(curl -fsSL "$IMAGE_URL.SHA256" | awk '{print $1}')
    [[ $(sha256sum "$BASE.part" | awk '{print $1}') = "$sum" ]] || die "checksum mismatch; download removed"
    mv "$BASE.part" "$BASE"
    ok "image verified (sha256 $sum)"
  fi
}

# cloud-init seed: a sudo user that logs in with a throwaway key (password: predarch).
write_seed() {
  local seed=$VM_DIR/seed
  mkdir -p "$seed"
  [[ -f $KEY ]] || ssh-keygen -q -t ed25519 -N '' -C predarch-test-vm -f "$KEY"
  printf 'instance-id: predarch-test\nlocal-hostname: predarch-vm\n' > "$seed/meta-data"
  cat > "$seed/user-data" <<EOF
#cloud-config
users:
  - name: predarch
    gecos: Predarch Tester
    groups: [wheel]
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    shell: /bin/bash
    lock_passwd: false
    plain_text_passwd: predarch
    ssh_authorized_keys:
      - $(<"$KEY.pub")
growpart: {mode: auto, devices: ["/"]}
resize_rootfs: true
EOF
  echo "$seed"
}

start_vm() {
  local display=$1
  running && die "the VM is already running (tools/test-vm.sh stop)"
  [[ -f $VARS ]] || install -m644 "$OVMF_VARS" "$VARS"

  local seed_pid="" args=()
  if [[ $display = headless ]]; then
    local seed
    seed=$(write_seed)
    python3 -m http.server -b 127.0.0.1 -d "$seed" "$SEED_PORT" >/dev/null 2>&1 &
    seed_pid=$!
    args+=(-display none -smbios "type=1,serial=ds=nocloud;s=http://10.0.2.2:$SEED_PORT/")
  else
    args+=(-device virtio-vga-gl -display "gtk,gl=on,grab-on-hover=off")
  fi

  qemu-system-x86_64 -name Predarch-test -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$RAM" \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
    -drive if=pflash,format=raw,file="$VARS" \
    -drive file="$DISK",format=qcow2,if=virtio,discard=unmap \
    -device qemu-xhci -device usb-tablet \
    -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22" \
    -audiodev none,id=snd0 \
    -pidfile "$PIDFILE" -daemonize "${args[@]}"

  info "waiting for the VM to boot"

  for _ in $(seq 1 120); do
    ssh_vm true 2>/dev/null && break
    sleep 2
  done
  [[ -n $seed_pid ]] && kill "$seed_pid" 2>/dev/null || true
  ssh_vm true || die "the VM didn't come up over SSH (port $SSH_PORT)"
  ok "VM is up (ssh: tools/test-vm.sh ssh)"
}

stop_vm() {
  running || return 0
  ssh_vm 'sudo systemctl poweroff' 2>/dev/null || true

  for _ in $(seq 1 30); do running && sleep 1; done; running || return 0
  kill "$(<"$PIDFILE")" 2>/dev/null || true
}

cmd_install() {
  need
  fetch_image
  if [[ ! -f $DISK ]]; then
    qemu-img create -q -f qcow2 -b "$BASE" -F qcow2 "$DISK" 40G
    rm -f "$VARS"
  fi
  start_vm headless

  step "Copying the repo into the VM"
  tar -C "$PREDARCH_ROOT" --exclude=.git -czf - . | ssh_vm 'rm -rf ~/predarch && mkdir ~/predarch && tar -xzf - -C ~/predarch'

  step "Running the installer in the VM"
  local start=$SECONDS
  local status=0
  ssh_vm -t "cd ~/predarch && PREDARCH_GIT_NAME='Predarch Tester' PREDARCH_GIT_EMAIL=tester@example.com ./install.sh --yes ${PREDARCH_INSTALL_ARGS:-}" \
    | tee "$VM_DIR/install.log" || status=${PIPESTATUS[0]}
  info "installer finished in $((SECONDS - start))s with status $status (log: $VM_DIR/install.log)"
  stop_vm
  ((status == 0)) || die "install failed in the VM"
  ok "installed. Boot it with a window: tools/test-vm.sh gui"
}

case ${1:-} in
  install) cmd_install ;;
  gui)     need; [[ -f $DISK ]] || die "no VM yet: tools/test-vm.sh install"; start_vm gui ;;
  ssh)     shift; ssh_vm -t "$@" ;;
  stop)    stop_vm ;;
  reset)   stop_vm; rm -f "$DISK" "$VARS"; ok "VM disk deleted" ;;
  *)       sed -n '2,/^set -E/{/^set/d;s/^# \{0,1\}//;p}' "$0"; exit 1 ;;
esac
