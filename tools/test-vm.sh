#!/usr/bin/env bash
# Test Archelon in a throwaway QEMU/KVM virtual machine.
#
#   tools/test-vm.sh install   fresh Arch VM, copy this repo in, run ./install.sh
#   tools/test-vm.sh gui       boot the VM with a window (after install)
#   tools/test-vm.sh frames    boot headless and screenshot it twice a second (boot check)
#   tools/test-vm.sh ssh       shell into the running VM
#   tools/test-vm.sh stop      power the VM off
#   tools/test-vm.sh reset     delete the VM disk (the downloaded image is kept)
#
# Needs: qemu-desktop edk2-ovmf (no root). Uses Arch's official cloud image,
# checksum-verified, as a read-only base; the VM writes to its own overlay disk.
set -Eeuo pipefail

ARCHELON_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib/common.sh
source "$ARCHELON_ROOT/lib/common.sh"

VM_DIR=${ARCHELON_VM_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/archelon-vm}
IMAGE_URL=https://geo.mirror.pkgbuild.com/images/latest/Arch-Linux-x86_64-cloudimg.qcow2
BASE=$VM_DIR/arch-cloudimg.qcow2
DISK=$VM_DIR/archelon-test.qcow2
VARS=$VM_DIR/efivars.fd
KEY=$VM_DIR/id_ed25519
PIDFILE=$VM_DIR/qemu.pid
SSH_PORT=${ARCHELON_VM_SSH_PORT:-2222}
SEED_PORT=${ARCHELON_VM_SEED_PORT:-8517}
RAM=${RAM:-6G}
CPUS=${CPUS:-6}
OVMF_CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd
OVMF_VARS=/usr/share/edk2/x64/OVMF_VARS.4m.fd

ssh_vm() {
  ssh -q -i "$KEY" -p "$SSH_PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=5 -o LogLevel=ERROR archelon@127.0.0.1 "$@"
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

# cloud-init seed: a sudo user that logs in with a throwaway key (password: archelon).
write_seed() {
  local seed=$VM_DIR/seed
  mkdir -p "$seed"
  [[ -f $KEY ]] || ssh-keygen -q -t ed25519 -N '' -C archelon-test-vm -f "$KEY"
  printf 'instance-id: archelon-test\nlocal-hostname: archelon-vm\n' > "$seed/meta-data"
  cat > "$seed/user-data" <<EOF
#cloud-config
users:
  - name: archelon
    gecos: Archelon Tester
    groups: [wheel]
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    shell: /bin/bash
    lock_passwd: false
    plain_text_passwd: archelon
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
    # Same GPU as the gui and frames modes, so the initramfs gets the right graphics driver.
    args+=(-device virtio-vga -display none -smbios "type=1,serial=ds=nocloud;s=http://10.0.2.2:$SEED_PORT/")
  else
    args+=(-device virtio-vga-gl -display "gtk,gl=on,grab-on-hover=off")
  fi

  qemu-system-x86_64 -name Archelon-test -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$RAM" \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
    -drive if=pflash,format=raw,file="$VARS" \
    -drive file="$DISK",format=qcow2,if=none,id=hd0,discard=unmap -device virtio-blk-pci,drive=hd0,bootindex=0 \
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
  tar -C "$ARCHELON_ROOT" --exclude=.git -czf - . | ssh_vm 'rm -rf ~/archelon && mkdir ~/archelon && tar -xzf - -C ~/archelon'

  step "Running the installer in the VM"
  local start=$SECONDS
  local status=0
  ssh_vm -t "cd ~/archelon && ARCHELON_GIT_NAME='Archelon Tester' ARCHELON_GIT_EMAIL=tester@example.com ./install.sh --yes ${ARCHELON_INSTALL_ARGS:-}" \
    | tee "$VM_DIR/install.log" || status=${PIPESTATUS[0]}
  info "installer finished in $((SECONDS - start))s with status $status (log: $VM_DIR/install.log)"
  stop_vm
  ((status == 0)) || die "install failed in the VM"
  ok "installed. Boot it with a window: tools/test-vm.sh gui"
}

# Boot without a window and save what the screen shows, twice a second, as PNGs.
cmd_frames() {
  need
  [[ -f $DISK ]] || die "no VM yet: tools/test-vm.sh install"
  running && die "the VM is already running (tools/test-vm.sh stop)"
  local out=$VM_DIR/frames mon=$VM_DIR/monitor.sock secs=${FRAME_SECONDS:-45}
  rm -rf "$out"; mkdir -p "$out"
  qemu-system-x86_64 -name Archelon-test -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$RAM" \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" -drive if=pflash,format=raw,file="$VARS" \
    -drive file="$DISK",format=qcow2,if=none,id=hd0 -device virtio-blk-pci,drive=hd0,bootindex=0 \
    -device virtio-vga -display none \
    -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22" \
    -monitor "unix:$mon,server,nowait" -pidfile "$PIDFILE" -daemonize
  step "Recording the boot"
  python3 - "$mon" "$out" "$secs" <<'PY'
import socket, sys, time, zlib, struct, os
mon, out, secs = sys.argv[1], sys.argv[2], float(sys.argv[3])
def png(ppm, dst):
    data = open(ppm, "rb").read()
    parts = data.split(maxsplit=4)              # P6 width height maxval pixels
    w, h, raw = int(parts[1]), int(parts[2]), parts[4]
    rows = b"".join(b"\0" + raw[y * w * 3:(y + 1) * w * 3] for y in range(h))
    def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    open(dst, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                          + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))
s = socket.socket(socket.AF_UNIX); s.connect(mon); s.settimeout(2)
t0, n, last = time.time(), 0, None
while time.time() - t0 < secs:
    ppm = f"{out}/f.ppm"
    s.sendall(f"screendump {ppm}\n".encode())
    time.sleep(0.5)
    try:
        s.recv(65536)
        cur = open(ppm, "rb").read()
        if cur != last:                         # keep only frames that changed
            png(ppm, f"{out}/{n:03d}-{time.time() - t0:05.1f}s.png"); last = cur; n += 1
    except (OSError, ValueError, IndexError):
        pass
os.remove(f"{out}/f.ppm") if os.path.exists(f"{out}/f.ppm") else None
print(n)
PY
  stop_vm
  ok "frames in $out"
}

case ${1:-} in
  install) cmd_install ;;
  gui)     need; [[ -f $DISK ]] || die "no VM yet: tools/test-vm.sh install"; start_vm gui ;;
  frames)  cmd_frames ;;
  ssh)     shift; ssh_vm -t "$@" ;;
  stop)    stop_vm ;;
  reset)   stop_vm; rm -f "$DISK" "$VARS"; ok "VM disk deleted" ;;
  *)       sed -n '2,/^set -E/{/^set/d;s/^# \{0,1\}//;p}' "$0"; exit 1 ;;
esac
