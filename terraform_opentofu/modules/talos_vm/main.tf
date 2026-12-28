###############################################################################
# Proxmox-VM für einen Talos-Kubernetes-Node
#
# Kapselt alle Talos-spezifischen VM-Einstellungen:
#   - kein QEMU-Guest-Agent (Talos hat keinen) -> ACPI-Shutdown, Stop on destroy
#   - kein Memory-Ballooning (feste RAM-Zuweisung, etcd mag keine Überraschungen)
#   - virtio-scsi-single + iothread + discard (thin ZFS-zvols)
#   - Boot-Order Disk vor CDROM: erster Boot fällt von leerer Disk auf das
#     ISO zurück (Talos Maintenance-Mode); nach der Installation bootet die
#     VM dauerhaft von Disk – das CDROM kann attached bleiben.
###############################################################################

resource "proxmox_virtual_environment_vm" "this" {
  name      = var.name
  vm_id     = var.vm_id
  node_name = var.node_name
  pool_id   = var.pool_id

  description = coalesce(var.description, "Talos ${var.role}-Node – verwaltet von OpenTofu (envs/prod)")

  # PVE sortiert Tags selbst – sort() verhindert permanenten Drift im Plan
  tags = sort(distinct(concat(["talos"], var.tags)))

  # Talos läuft ohne qemu-guest-agent; PVE nutzt ACPI, Destroy = Stop
  # TODO-Recherche: siderolabs/qemu-guest-agent als Talos-System-Extension
  # (Image-Factory-Schematic) – wäre Voraussetzung für agent.enabled = true
  # und IP-Erkennung via wait_for_ip.
  agent {
    enabled = false
  }
  stop_on_destroy = true

  on_boot = true
  started = true

  # KEIN startup-Block: PVE prüft für 'startup' Sys.Modify auf / (quasi
  # root-only, verifiziert 2026-12-28 per API-Test) – für das Token per
  # Design (niemals ACL auf /) unerreichbar. Boot-Reihenfolge nach
  # Host-Reboot bleibt damit unsortiert; Talos verträgt das (Quorum bildet
  # sich mit der CP-Mehrzahl, VIP sichert die API). Optionale manuelle
  # Ordnung als root: qm set <id> --startup order=1|2 (driftet nicht,
  # Tofu verwaltet startup nicht).

  cpu {
    cores   = var.cores
    sockets = 1
    # "host": Single-Host-Setup ohne Live-Migration -> volle CPU-Features
    type = var.cpu_type
  }

  memory {
    dedicated = var.memory_mb
    # floating = 0 (Default) lässt den Ballooning-Device weg -> fixes RAM
    floating = 0
  }

  # q35 als modernes Chipset; SeaBIOS reicht – das metal-ISO bootet legacy
  machine = "q35"
  bios    = "seabios"

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = var.datastore_id
    interface    = "scsi0"
    size         = var.disk_gb
    iothread     = true
    # Thin-Provisioning (ZFS zvol): TRIM/Discard an den Storage durchreichen
    discard = "on"
  }

  # Talos-metal-ISO als Installationsmedium (fix gepinnte Version im Root-Modul).
  # q35 unterstützt nur ide0/ide2 – der Provider-Default ide3 wäre ungültig.
  cdrom {
    interface = "ide2"
    file_id   = var.iso_file_id
  }

  # Disk zuerst: leere Disk hat keinen Boot-Sektor -> SeaBIOS fällt auf das
  # CDROM (ISO, Maintenance-Mode) zurück. Nach apply-config + Reboot bootet
  # die VM von scsi0 und ignoriert das ISO.
  boot_order = ["scsi0", "ide2"]

  network_device {
    bridge      = var.bridge
    model       = "virtio"
    # Gepinnte MAC: haelt die dnsmasq-dhcp-host-Lease (Target-IP) stabil,
    # auch über Destroy/Re-Create der VM hinweg.
    mac_address = var.mac_address
  }

  operating_system {
    type = "l26"
  }

  # Headless-Server-OS: kein Eingabegerät nötig
  tablet_device = false
}
