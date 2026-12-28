---
title: Modules
description: Geteilte OpenTofu-Module für alle Env-Roots
---

# Modules

Geteilte Module, eingebunden von den Env-Roots
[`../envs/`](../envs/README.md) via `source = "../../modules/<name>"`.

## talos_vm

Proxmox-VM für genau einen Talos-Node (`proxmox_virtual_environment_vm`).
Kapselt alle Talos-spezifischen Defaults:

- kein QEMU-Guest-Agent (`agent.enabled = false`) + `stop_on_destroy = true`
  (TODO-Recherche: `siderolabs/qemu-guest-agent` als System-Extension – siehe TODO.md)
- kein Memory-Ballooning (`floating = 0`) – fixes RAM, etcd-freundlich
- `virtio-scsi-single` + `iothread`, `discard = "on"` (thin ZFS-zvols)
- `q35` + `seabios`, CDROM fix auf `ide2` (q35 erlaubt nur ide0/ide2 – der
  Provider-Default `ide3` wäre ungültig!)
- Boot-Order `["scsi0", "ide2"]`: erster Boot fällt von leerer Disk auf das
  ISO (Maintenance-Mode), nach der Installation bootet die VM von Disk
- Tags immer `sort()`iert (PVE sortiert selbst – sonst permanenter Drift)
- Startup-Order: Control Plane 1, Worker 2 (etcd zuerst)

Siehe `talos_vm/variables.tf` für alle Parameter; die Node-Map (Rollen, IPs,
Sizing) liegt im jeweiligen Env-Root.
