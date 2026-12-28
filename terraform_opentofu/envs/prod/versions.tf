# Fixe Pins – Versionsupdate nur bewusst (siehe TODO.md → Versionsmatrix).
# Kernregel: siderolabs/talos embeded einen Talos-SDK-Contract, der zur
# Talos-Minor-Line passen muss (0.12.0 -> SDK v1.14 -> Talos v1.14.x / K8s v1.37.x).
terraform {
  required_version = "= 1.12.5"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.127.0"
    }
    talos = {
      source  = "siderolabs/talos"
      version = "0.12.0"
    }
  }
}
