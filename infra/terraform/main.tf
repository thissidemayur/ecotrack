locals {
  ssh_public_key   = trimspace(file(pathexpand(var.ssh_public_key_path)))
  ssh_private_key  = trimsuffix(var.ssh_public_key_path, ".pub")
  inventory_output = "${path.module}/../ansible/inventory.ini"
}

# One shared base image; each VM gets a thin copy-on-write disk on top of it.
resource "libvirt_volume" "base" {
  name   = "ecotrack-ubuntu-22.04-base.qcow2"
  pool   = var.storage_pool
  source = var.base_image_url
  format = "qcow2"
}

resource "libvirt_volume" "disk" {
  for_each       = var.vms
  name           = "${each.key}.qcow2"
  pool           = var.storage_pool
  base_volume_id = libvirt_volume.base.id
  size           = each.value.disk_gb * 1024 * 1024 * 1024
}

# cloud-init: hostname, admin user, SSH key (no passwords anywhere)
resource "libvirt_cloudinit_disk" "init" {
  for_each = var.vms
  name     = "${each.key}-init.iso"
  pool     = var.storage_pool
  user_data = templatefile("${path.module}/templates/user-data.tftpl", {
    hostname   = each.key
    admin_user = var.admin_user
    ssh_key    = local.ssh_public_key
  })
}

resource "libvirt_domain" "vm" {
  for_each  = var.vms
  name      = each.key
  memory    = each.value.memory_mb
  vcpu      = each.value.vcpus
  autostart = true
  cloudinit = libvirt_cloudinit_disk.init[each.key].id

  cpu {
    mode = "host-passthrough"
  }

  disk {
    volume_id = libvirt_volume.disk[each.key].id
  }

  network_interface {
    network_name   = var.network_name
    wait_for_lease = true # apply waits until the VM has an IP, so outputs are real
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }
}

# Terraform -> Ansible hand-off. This reads the VM IPs, so Terraform
# automatically creates the file only AFTER the VMs exist (implicit dependency).
resource "local_file" "ansible_inventory" {
  filename        = local.inventory_output
  file_permission = "0644"
  content = templatefile("${path.module}/templates/inventory.tftpl", {
    app_ip      = libvirt_domain.vm["app-node"].network_interface[0].addresses[0]
    monitor_ip  = libvirt_domain.vm["monitor-node"].network_interface[0].addresses[0]
    admin_user  = var.admin_user
    private_key = local.ssh_private_key
  })
}
