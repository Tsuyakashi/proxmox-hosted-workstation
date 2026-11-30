module "vm" {
  source = "git::https://github.com/Tsuyakashi/iac-proxmox-lab.git//modules/pve-vm?ref=modules/v0.2.0"

  node_name = var.proxmox_node
  name      = "macos-workstation" # gpu-arbiter matches the guest by this name
  tags      = ["workstation", "gpu", "macos"]
  os_type   = "other"

  # workstation.sh owns start/stop: no autostart race with the Ubuntu CT.
  on_boot = false
  started = false

  # The shared game disks live here: no accidental destroy of the VM.
  protection = var.protection

  cpu         = { cores = var.cores, type = "host" }
  memory      = var.memory
  secure_boot = false

  # SATA everywhere: Windows sees it without the virtio-win drivers.
  disk = {
    interface   = "virtio0",
    size        = 100,
    file_format = "raw"
  }
  extra_disks = [
  ]

  #   cdrom = var.iso_file_id == null ? null : { file_id = var.iso_file_id, interface = "ide2" }
  cdrom = { file_id = var.iso_file_id, interface = "ide0" }


  networks = [{
    bridge      = "vmbr0"
    mac_address = "BC:24:11:F9:5D:83"
    model       = "virtio"
    firewall    = false
  }]

  agent = { enabled = var.agent_enabled }

  # gpu_primary = false only for a from-scratch install: OVMF has no GOP for
  # the card, so the installer needs the emulated VGA + noVNC until the NVIDIA
  # driver is in.
  vga_type = var.gpu_primary ? "none" : "std"

  hostpci = [
    { mapping = "gtx1660s", xvga = var.gpu_primary },
    { mapping = "usb-xhci" },
    { mapping = "usb-ehci1" },
    { mapping = "usb-ehci2" },
    { mapping = "onboard-audio" },
  ]
}
