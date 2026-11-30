variable "proxmox_node" {
  type    = string
  default = "bare-pve"
}

variable "proxmox_api_token" {
  type      = string
  sensitive = true
}

variable "cores" {
  type    = number
  default = 4
}

variable "memory" {
  description = "MiB. Same as the Ubuntu CT: they never run at the same time."
  type        = number
  default     = 12288
}

variable "protection" {
  description = "Proxmox protection flag on the VM. Clear it deliberately before any destroy/replace."
  type        = bool
  default     = true
}

variable "iso_file_id" {
  description = "Installer ISO in the CD drive; null = no CD drive."
  type        = string
  default     = "local:iso/LongQT-OpenCore-v0.7.iso" # becomes "none" after initial setup
}

variable "gpu_primary" {
  description = "x-vga on the card (output to the monitor). false only until Windows + the NVIDIA driver are installed."
  type        = bool
  default     = false # becomes true after inital setup
}

variable "agent_enabled" {
  description = "QEMU guest agent channel. true only after the virtio guest tools are installed in Windows."
  type        = bool
  default     = false
}
