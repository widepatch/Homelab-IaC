output "vm_id" {
  description = "PVE-VM-ID"
  value       = proxmox_virtual_environment_vm.this.vm_id
}

output "name" {
  description = "VM-Name"
  value       = proxmox_virtual_environment_vm.this.name
}
