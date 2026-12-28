# Sensitive Outputs: lokal speichern (gitignored!), niemals committen:
#   tofu output -raw kubeconfig  > ~/.kube/config
#   tofu output -raw talosconfig > talosconfig   (chmod 600)
# Achtung: TALOSCONFIG muss auf den Dateipfad zeigen, z. B.:
#   export TALOSCONFIG=$(pwd)/talosconfig

output "kubeconfig" {
  description = "admin-kubeconfig für den Cluster (sensitive)"
  value       = talos_cluster_kubeconfig.this.kubeconfig_raw
  sensitive   = true
}

output "talosconfig" {
  description = "talosconfig mit allen Nodes/Endpoints (sensitive)"
  value       = data.talos_client_configuration.this.talos_config
  sensitive   = true
}

output "cluster_endpoint" {
  description = "Kubernetes-API-Endpoint (VIP)"
  value       = var.cluster_endpoint
}

output "cluster_vip" {
  description = "Layer-2-VIP (sharedIP) der Control Plane"
  value       = var.cluster_vip
}

output "control_plane_ips" {
  description = "IPs der Control-Plane-Nodes (Map-Iteration = lexikalisch)"
  value       = local.controlplane_ips
}

output "worker_ips" {
  description = "IPs der Worker-Nodes"
  value       = local.worker_ips
}

output "vm_ids" {
  description = "PVE-VM-IDs je Node"
  value       = { for name, vm in module.talos_vm : name => vm.vm_id }
}

output "pve_version" {
  description = "PVE-Version des Hosts (Connection-Check)"
  value       = data.proxmox_version.pve.version
}
