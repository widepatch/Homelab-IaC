# Fixe Pins – Versionsupdate nur bewusst (devbox.json + Registry prüfen).
terraform {
  required_version = "= 1.12.5"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.127.0"
    }
  }
}
