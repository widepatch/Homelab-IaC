###############################################################################
# Cluster-Definition "prod" – der eine echte Cluster auf dem Metal-Host.
# Alle Werte sind nicht-secret und haben bewusst Defaults (kein tfvars nötig);
# überschreibbar via terraform.tfvars (gitignored) oder -var-Flags.
###############################################################################

# --- Proxmox (Infra) ----------------------------------------------------------

variable "proxmox_endpoint" {
  description = "Proxmox-VE-API-Endpoint (mit abschließendem /)"
  type        = string
  default     = "https://10.0.10.1:8006/"
}

variable "proxmox_node_name" {
  description = "PVE-Node-Name des Metal-Hosts"
  type        = string
  default     = "homelab"
}

variable "proxmox_pool_id" {
  description = "PVE-Resource-Pool (ACL-Anker des API-Tokens)"
  type        = string
  default     = "tofu"
}

variable "iso_datastore_id" {
  description = "Storage für ISOs (dir auf sdb)"
  type        = string
  default     = "local"
}

variable "vm_datastore_id" {
  description = "Storage für VM-Disks (ZFS-Pool auf sda) – VOR apply anlegen!"
  type        = string
  default     = "local-zfs"
}

variable "vm_bridge" {
  description = "Bridge für die Node-NICs (trägt VLAN 10 UNTAGGED – kein vlan_id setzen)"
  type        = string
  default     = "mgmt"
}

# --- Talos-Cluster ------------------------------------------------------------

variable "cluster_name" {
  description = "Talos-Cluster-Name (u. a. kubeconfig-Context)"
  type        = string
  default     = "homelab"
}

variable "cluster_vip" {
  description = "Layer-2-VIP für die Kubernetes-API (Talos sharedIP)"
  type        = string
  default     = "10.0.10.50"
}

variable "cluster_endpoint" {
  description = "Kubernetes-API-Endpoint (VIP) – muss vor Config-Generierung feststehen"
  type        = string
  default     = "https://10.0.10.50:6443"
}

variable "gateway" {
  description = "Default-Gateway der Nodes (dnsmasq/PVE-Host)"
  type        = string
  default     = "10.0.10.1"
}

variable "nameservers" {
  description = "DNS-Server der Nodes"
  type        = list(string)
  default     = ["10.0.10.1"]
}

variable "node_cidr_prefix" {
  description = "Prefix-Länge der Node-Adressen (MGMT-Netz)"
  type        = number
  default     = 24
}

variable "mgmt_subnet" {
  description = "MGMT-Netz der Nodes (CIDR) – pinnt etcd-Advertise-IP und kubelet-Node-IP. WICHTIG (2026-12-29): Ohne Pin wählt Talos die 'first routable address' als Node-Adresse – mit Cilium ist das die cilium_host-IP aus dem Pod-CIDR! Folge: etcd-Member-URLs + kubelet-InternalIP zeigten auf Pod-IPs -> Kaltstart-Deadlock nach Host-Reboot (etcd brauchte das Cilium-Overlay, Cilium den Apiserver, der Apiserver das etcd-Quorum). Siehe cluster.etcd.advertisedSubnets + KubeNodeConfig.nodeIP.validSubnets."
  type        = string
  default     = "10.0.10.0/24"
}

variable "install_disk" {
  description = "Ziel-Disk der Talos-Installation (scsi0 -> /dev/sda im Guest)"
  type        = string
  default     = "/dev/sda"
}

# --- Versionen (fix gepinnt – siehe TODO.md: Versionsmatrix) ------------------

variable "talos_version" {
  description = "Exakte Talos-Version für ISO + Installer-Image (Patch-Level)"
  type        = string
  default     = "v1.14.9"

  validation {
    condition     = startswith(var.talos_version, "${var.talos_config_contract}.")
    error_message = "talos_version muss zur talos_config_contract-Minor-Line passen (Provider-SDK-Contract!): v1.14.x erwartet."
  }
}

variable "talos_config_contract" {
  description = "Talos-Config-Generierungs-Contract (Minor reicht; MUSS zum eingebetteten SDK des Providers 0.12.0 passen)"
  type        = string
  default     = "v1.14"
}

variable "talos_installer_schematic" {
  description = "Image-Factory-Schematic des Installer-Images (Stock = GitHub-metal-ISO ohne Extensions, ID versionsunabhaengig). Seit Talos 1.14 liegt der Installer NICHT mehr auf ghcr.io/siderolabs/installer (nur noch <= 1.13.x), sondern unter factory.talos.dev/metal-installer/<schematic>:<version>"
  type        = string
  default     = "376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba"
}

variable "kubernetes_version" {
  description = "Kubernetes-Version (Default-Pairing von Talos 1.14; Bump = upgrade-k8s via talos_cluster)"
  type        = string
  default     = "v1.37.0"
}

variable "talos_iso_checksum" {
  description = "SHA-256 des metal-amd64.iso – Input für scripts/push-talos-iso.sh (Verifikation des Host-Downloads; bei Versions-Bump zwingend mit aktualisieren)"
  type        = string
  default     = "925a5a76633d9012f80a35d031c1a3dc0ac5fd106e8b21adc9c5ea9b36edb6aa"
}

# --- Nodes ---------------------------------------------------------------------

variable "nodes" {
  description = "Node-Map: Name -> Rolle, statische IP (ohne Prefix), VM-ID, Sizing, feste MAC"
  type = map(object({
    role   = string # controlplane | worker
    ip     = string
    vm_id  = number
    cores  = number
    memory = number # MiB
    disk   = number # GiB
    mac    = string # gepinnte virtio-MAC (MUSS zur dnsmasq-dhcp-host-Lease passen!)
  }))
  default = {
    "cp-1" = {
      role   = "controlplane"
      ip     = "10.0.10.11"
      vm_id  = 101
      cores  = 2
      memory = 2048
      disk   = 20
      mac    = "BC:24:11:76:9E:61"
    }
    "cp-2" = {
      role   = "controlplane"
      ip     = "10.0.10.12"
      vm_id  = 102
      cores  = 2
      memory = 2048
      disk   = 20
      mac    = "BC:24:11:C5:E6:30"
    }
    "cp-3" = {
      role   = "controlplane"
      ip     = "10.0.10.13"
      vm_id  = 103
      cores  = 2
      memory = 2048
      disk   = 20
      mac    = "BC:24:11:9C:DD:F6"
    }
    "worker-1" = {
      role   = "worker"
      ip     = "10.0.10.14"
      vm_id  = 104
      cores  = 4
      memory = 8192
      disk   = 40
      mac    = "BC:24:11:53:1B:8D"
    }
    "worker-2" = {
      role   = "worker"
      ip     = "10.0.10.15"
      vm_id  = 105
      cores  = 4
      memory = 8192
      disk   = 40
      mac    = "BC:24:11:C8:97:A1"
    }
  }

  validation {
    condition = alltrue([
      for name, n in var.nodes :
      contains(["controlplane", "worker"], n.role)
    ])
    error_message = "role muss 'controlplane' oder 'worker' sein."
  }

  # Eindeutige VM-IDs und IPs (Sonst: PVE-Kollision bzw. Talos-Verwirrung)
  validation {
    condition = alltrue([
      length(distinct([for n in values(var.nodes) : n.vm_id])) == length(var.nodes),
      length(distinct([for n in values(var.nodes) : n.ip])) == length(var.nodes),
    ])
    error_message = "vm_id und ip müssen über alle Nodes eindeutig sein."
  }
}
