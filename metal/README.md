---
title: Metal Host
description: Documentation for metal
---

# Metal Host

Host: `homelab` / `homelab.lab.bruell.tech` (10.0.10.1) – Supermicro SSG-6048R-E1CR36L,
2× Xeon E5-2680 v4 (56 Threads), 48 GiB DDR4-ECC, PVE 9.

## Storage-Architektur (Zielbild, beschlossen 2026-12-27)

| Slot | Platte | Rolle | Redundanz |
|---|---|---|---|
| NVMe ×2 | Samsung 970 EVO Plus 250 GB ×2 | Root: LUKS + Btrfs-RAID1 (`debian_root`), je NVMe an einem eigenen CPU-Sockel/NUMA-Node | ✅ Mirror (war schon gut) |
| `sda` | Seagate Barracuda ST1000DM003-1ER162, 1 TB | VM-Storage (ZFS-Pool, per `/dev/disk/by-id`) | ✅ solo → Mirror, sobald die neue Platte da ist |
| **Neue Platte** (ersetzt `sdc`) | 2 TB, CMR, 7200er (Empfehlung: gebrauchte Exos / neue Toshiba N300 / WD Red Plus) | Mirror-Partner für `sda` | ✅ schließt Storage-Lücke |
| `sdd` | Hitachi CinemaStar HCS5C3232SLA380, 320 GB | ESP-Backup (Boot-Redundanz) | ✅ schließt Boot-Lücke |
| `sdb` | Samsung 850 EVO 250 GB | ESP (`/boot/efi`, 1 GB) + ISOs | über `sdd` abgesichert |
| Cloud | Hetzner Object Storage / Backblaze B2 | Offsite-Backup der Zustandsdaten (restic/Velero, client-seitig verschlüsselt) | ✅ macht's zum 3-2-1 |

**Entsorgt:** `sdc` (Hitachi Ultrastar HDS721010DLE630, 1 TB) – 302 Reallocated +
1.432 Pending Sectors, genullt und ausgebaut am 2026-12-27/28. Der alte
ZFS-Pool `forgejo-new` (sda+sdc, nie importiert, Altdaten) ist damit endgültig weg.

### Boot-Kette (redundant)

```
Einschalten → UEFI wählt Boot-Eintrag
                 ├─ 1. Wahl:  ESP auf sdb  → Bootloader → LUKS → Root-RAID1 (NVMe)
                 └─ 2. Wahl:  ESP-Kopie auf sdd → Bootloader → LUKS → Root-RAID1 (NVMe)
```

Ohne ESP-Backup wäre `sdb` ein Single Point of Failure: Datengespiegelt ja,
aber ohne Bootpartition startet nichts. Die ESP-Kopie auf `sdd` + zweiter
EFI-Boot-Eintrag (`efibootmgr`) schließt das.

### 3-2-1-Backup

| Regel | Umsetzung |
|---|---|
| 3 Kopien | Produktiv (ZFS-Pool) · Mirror-Partner · Cloud |
| 2 Medien | Lokale Platten + Object Storage |
| 1 offsite | Cloud (verschlüsselt, <1 €/Monat bei 5–20 GB Zustandsdaten) |

Gesichert werden: Keycloak-DB, OpenBao (Raft-Snapshots + **Unseal-Keys offline!**),
PVC-Inhalte, etcd-Snapshots, Tofu-State, Host-Configs. Der Cluster selbst
(Infrastruktur) ist GitOps und lebt im Repo → rebuildbar.

⚠️ Backup- und Unseal-Keys niemals nur in den Systemen lagern, die gesichert
werden (Henne-Ei). Offline-Kopie (Keeper/Bitwarden/Ausdruck).

### Platten-Identifikation (fürs Aus-/Umbauen)

> Übersicht aller Platten inkl. Gesundheitszustand (SMART): [Festplatten.md](Festplatten.md)

| Gerät | Etikett | Serial |
|---|---|---|
| `sda` | Seagate Barracuda 1 TB | Z4YE6RSM |
| `sdb` | Samsung 850 EVO 250 GB | S2R6NX0J984076P |
| `sdd` | Hitachi CinemaStar 320 GB (2,5″) | SCK207MM34THJC |
| NVMe 0/1 | 970 EVO Plus 250 GB | S4EUNM0W211763H / S4EUNG0M145272P |

Gerätenamen (`sdX`) können beim Ausbau rotieren – Pools und Mounts daher immer
per `/dev/disk/by-id` bzw. UUID referenzieren.

### Umsetzungs-Roadmap

1. [x] Hygiene-Wipe 2026-12-27: sda, sdc, sdd komplett genullt; sdb hinter der
       ESP; SMART-Long-Tests auf allen Platten (Logs: `/tmp/opencode-wipe/`)
2. [ ] `sdc` ausbauen, Entsorgung
3. [ ] `/etc/pve/storage.cfg` anlegen: `local` (dir) + ZFS-Pool auf `sda`;
       `zfs_arc_max` deckeln (~5 GiB) – sonst frisst der ARC-Cache das RAM
4. [ ] ESP-Backup auf `sdd` einrichten (Partition + Kopie + 2. Boot-Eintrag)
5. [ ] Cloud-Bucket anlegen, restic/Velero + etcd-/OpenBao-Snapshots anbinden
6. [ ] Neue 2-TB-Platte: `zpool attach` → Mirror, danach Pool wächst ggf. per
       `autoexpand` auf 1 TB Kapazität (begrenzt durch `sda`)

### Betriebshinweise

- **RAM ist der Flaschenhals, nicht CPU** (47 GiB sichtbar, kein Swap):
  Basis ~29 GiB (PVE + 3 CP + 2 Worker + ARC), Windows-VM (600) on demand mit
  Auto-Ballooning 8–16 GiB (`qm set 600 --balloon 8192`)
- Cluster-Regel: **entweder alles an, alles aus, oder exakt eine CP zu** –
  nie 2 von 3 Control-Plane-Nodes stoppen (etcd-Quorum)
- Wipe-/Test-Logs des 2026-12-27-Runs: `homelab:/tmp/opencode-wipe/`
  (SMART-Baselines `smart-before-*.txt`, Wipe `wipe.log`, `wipe-sdb.log`)
