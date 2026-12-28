# TLS wird über die lokal vertrauenswürdige PVE-Cluster-Root-CA geprüft
# (scripts/trust-pve-ca.sh + SSL_CERT_FILE in devbox.json), nicht per insecure = true.
# Das API-Token kommt ausschließlich aus PROXMOX_VE_API_TOKEN (keine Secrets im Repo).
provider "proxmox" {
  endpoint = var.proxmox_endpoint
}

# talos-Provider braucht keine globale Konfiguration; alle Ressourcen
# bekommen Endpoints/Credentials als Attribute.
provider "talos" {}

# Connection-Check: `tofu plan` ruft die echte PVE-API auf und beweist TLS + Auth.
data "proxmox_version" "pve" {}
