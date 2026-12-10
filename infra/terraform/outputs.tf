output "vm_ips" {
  description = "IP address of each VM"
  value       = { for name, vm in libvirt_domain.vm : name => vm.network_interface[0].addresses[0] }
}

output "inventory_file" {
  description = "Generated Ansible inventory"
  value       = local_file.ansible_inventory.filename
}
