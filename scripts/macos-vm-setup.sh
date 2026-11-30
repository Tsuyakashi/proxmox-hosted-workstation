#!/bin/bash
# Root-only settings that Terraform (API token) can't set. Run on bare-pve:
#   ssh bare-pve bash -s -- <vmid> < scripts/macos-vm-setup.sh
set -euo pipefail

VMID=${1:?usage: macos-vm-setup.sh <vmid>}
IMG=/var/lib/vz/template/iso/BaseSystem.img
STORE=local-lvm
ARGS="-cpu host,vendor=GenuineIntel,+invtsc,+hypervisor,kvm=on,vmware-cpuid-freq=on -device qemu-xhci,id=xhci -device usb-kbd,bus=xhci.0 -device usb-tablet,bus=xhci.0 -global nec-usb-xhci.msi=off -global ICH9-LPC.acpi-pci-hotplug-with-bridge-support=off"

[ -f "$IMG" ] || { echo "missing $IMG"; exit 1; }
qm config "$VMID" | grep -q '^name: macos-workstation$' || { echo "vm $VMID is not macos-workstation"; exit 1; }

qm set "$VMID" --hookscript local:snippets/gpu-arbiter.sh
qm set "$VMID" --tablet 0
qm set "$VMID" --args "$ARGS"

# Recovery image as a real disk on ide2 (not cdrom); skipped if already attached.
if ! qm config "$VMID" | grep -q '^ide2:'; then
  qm disk import "$VMID" "$IMG" "$STORE"
  vol=$(qm config "$VMID" | sed -n 's/^unused0: \([^,]*\).*/\1/p')
  [ -n "$vol" ] || { echo "no unused0 after import"; exit 1; }
  qm set "$VMID" --ide2 "$vol,cache=unsafe"
fi

qm config "$VMID"