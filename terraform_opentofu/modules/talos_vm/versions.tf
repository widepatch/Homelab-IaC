# Source-Deklaration für den Provider-Lookup im Modul.
# Versions-Pins bewusst NUR im Env-Root (envs/prod/versions.tf) – Module
# deklarieren nur die Quelle, der Root entscheidet über die Version.
terraform {
  required_providers {
    proxmox = {
      source = "bpg/proxmox"
    }
  }
}
