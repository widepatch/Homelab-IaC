variable "name" {
  description = "VM-Name (Kurzname des Nodes, z. B. cp-1; muss ein gültiger DNS-Name sein)"
  type        = string
}

variable "vm_id" {
  description = "PVE-VM-ID (fest vergeben, ausreißerfrei – z. B. 101-105 für prod)"
  type        = number

  validation {
    condition     = var.vm_id >= 100 && var.vm_id <= 999
    error_message = "VM-IDs für Talos-Cluster: 100-999 (unter 100 reserviert, ab 1000 zukünftige Envs)."
  }
}

variable "role" {
  description = "Talos-Rolle des Nodes"
  type        = string

  validation {
    condition     = contains(["controlplane", "worker"], var.role)
    error_message = "role muss 'controlplane' oder 'worker' sein."
  }
}

variable "node_name" {
  description = "PVE-Node, auf dem die VM läuft"
  type        = string
}

variable "pool_id" {
  description = "PVE-Resource-Pool (Ankerpunkt für die Token-ACL, z. B. 'tofu')"
  type        = string
}

variable "description" {
  description = "VM-Beschreibung (Default: generierter Text mit Rolle)"
  type        = string
  default     = null
}

variable "tags" {
  description = "Zusätzliche PVE-Tags (Modul ergänzt automatisch 'talos')"
  type        = list(string)
  default     = []
}

variable "cores" {
  description = "vCPU-Cores"
  type        = number
  default     = 2
}

variable "cpu_type" {
  description = "PVE-CPU-Typ (Default 'host' – Single-Host, keine Migration)"
  type        = string
  default     = "host"
}

variable "memory_mb" {
  description = "RAM in MiB – fixes, ohne Ballooning"
  type        = number
  default     = 2048
}

variable "disk_gb" {
  description = "Boot-Disk in GiB (scsi0, auf dem VM-Storage)"
  type        = number
  default     = 20
}

variable "datastore_id" {
  description = "Storage für die Boot-Disk (z. B. 'local-zfs')"
  type        = string
}

variable "bridge" {
  description = "Network Bridge (z. B. 'mgmt' – trägt VLAN 10 untagged)"
  type        = string
}

variable "mac_address" {
  description = "Feste MAC-Adresse der virtio-NIC (null = PVE generiert). WICHTIG: Die dnsmasq-dhcp-host-Leases binden die Target-IPs an konkrete MACs – ohne Pinning bekommt jede NEU erstellte VM eine Zufalls-MAC, der Maintenance-Node landet im DHCP-Pool und talos_machine_configuration_apply findet node=<Target-IP> nicht (Trouble 2026-12-28)."
  type        = string
  default     = null
}

variable "iso_file_id" {
  description = "File-ID des gepinnten Talos-metal-ISO auf dem ISO-Storage – Host-Prerequisite, bereitgestellt & SHA-verifiziert durch scripts/push-talos-iso.sh (NICHT Teil des Tofu-Apply)"
  type        = string
}
