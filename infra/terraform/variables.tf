variable "libvirt_uri" {
  description = "libvirt connection URI"
  type        = string
  default     = "qemu:///system"
}

variable "storage_pool" {
  description = "libvirt storage pool for disks"
  type        = string
  default     = "default"
}

variable "network_name" {
  description = "libvirt network the VMs attach to (NAT, gives each VM an IP via DHCP)"
  type        = string
  default     = "default"
}

variable "base_image_url" {
  description = "Ubuntu cloud image used as the base disk"
  type        = string
  default     = "https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img"
}

variable "admin_user" {
  description = "Admin user created by cloud-init; Ansible connects as this user"
  type        = string
  default     = "devops"
}

variable "ssh_public_key_path" {
  description = "Public key injected into the VMs"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "vms" {
  description = "VMs to create"
  type = map(object({
    memory_mb = number
    vcpus     = number
    disk_gb   = number
  }))
  default = {
    "app-node" = {
      memory_mb = 4096 # Next.js image build needs headroom
      vcpus     = 2
      disk_gb   = 25
    }
    "monitor-node" = {
      memory_mb = 1024
      vcpus     = 1
      disk_gb   = 10
    }
  }
}
