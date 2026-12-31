#!/bin/bash
# Lets `pideck-session scout` listen to radios that only exist in a kernel:
# three routers by hostapd, and Bluetooth devices by bumble. Everything in
# between is real and from Debian 13, such as iw, NetworkManager and BlueZ.
#
#   tests/radio.sh target/debug/pideck-session
#
# Needs qemu-system-x86, genisoimage and access to /dev/kvm. The chip of a real
# Pi may behave differently.
set -euo pipefail
cd "$(dirname "$0")/.."
scout=$(realpath "$1")
image=${DEBIAN_IMAGE:-debian-13-generic-amd64.qcow2}
site=https://cloud.debian.org/images/cloud/trixie/latest
work=$(mktemp -d)

if [ ! -e "$image" ]; then
    curl -fsSL --retry 3 -o "$image" "$site/$(basename "$image")"
    sum=$(curl -fsSL --retry 3 "$site/SHA512SUMS" | awk -v f="$(basename "$image")" '$2 == f { print $1 }')
    echo "$sum  $image" | sha512sum --check --strict
fi
qemu-img create -q -f qcow2 -b "$(realpath "$image")" -F qcow2 "$work/disk.qcow2" 8G
ssh-keygen -q -t ed25519 -N '' -f "$work/key"
cat > "$work/meta-data" <<< $'instance-id: radio\nlocal-hostname: radio'
cat > "$work/user-data" <<CLOUD
#cloud-config
users:
  - name: deck
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys: [ "$(cat "$work/key.pub")" ]
CLOUD
genisoimage -quiet -output "$work/seed.iso" -volid cidata -joliet -rock "$work/user-data" "$work/meta-data"

qemu-system-x86_64 -enable-kvm -cpu host -smp 2 -m 2048 \
    -drive "file=$work/disk.qcow2,if=virtio" -drive "file=$work/seed.iso,media=cdrom" \
    -netdev user,id=n,hostfwd=tcp:127.0.0.1:2243-:22 -device virtio-net,netdev=n \
    -display none -serial "file:$work/serial.log" &
machine=$!
trap 'kill $machine 2>/dev/null || true' EXIT

options=(-q -i "$work/key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
until ssh "${options[@]}" -p 2243 deck@127.0.0.1 'cloud-init status --wait' > /dev/null 2>&1; do
    [ $SECONDS -lt 420 ] || { tail -30 "$work/serial.log"; exit 1; }
    sleep 3
done
echo "the machine is there after $SECONDS s"
scp "${options[@]}" -P 2243 "$scout" tests/radio-inside.sh tests/radio.py deck@127.0.0.1:
ssh "${options[@]}" -p 2243 deck@127.0.0.1 './radio-inside.sh pideck-session'
