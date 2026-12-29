# Backup & Restore (3-2-1)

Backup-Architektur für den Homelab-Cluster: **Backrest** (restic-Web-UI) auf dem
PVE-Host als zentrale Orchestrierung, ergänzt um etcd-Snapshots des Clusters.

## 3-2-1-Bilanz

| Kopie | Medium | Ort | Werkzeug |
|---|---|---|---|
| 1 (Live) | ZFS-Pool `local-zfs` (**Single-Disk**, 1-TB-Seagate-HDD) | PVE-Host, Dataset `appdata` | – (Betrieb) |
| 2 | HDD (1 TB, ext4, Hitachi) | PVE-Host, `/mnt/hdd` | restic via Backrest |
| 3 (offsite) | S3 | Cloud-Provider | restic via Backrest |
| Cluster-State | – | Git-Repo (Flux) + S3 | `talos-backup` (etcd-Snapshots) |

Drei Kopien auf drei getrennten Geräten, eine ausser Haus – plus das Git-Repo
als vierter, versionierter Stand des gesamten Cluster-Zustands. **Wichtig:** Es
gibt *kein* RAID – der Live-Pool ist eine Single-Disk auf derselben Seagate wie
die VM-Disks (die zweite NVMe ist aktuell ungenutzt). Ausfallsicherheit kommt
also allein aus der restic-Kette (HDD + S3) – die Rettung ist das Backup, nicht
der Spiegel.

## Architektur

```text
                    PVE-Host (alles in einer Kiste – bewusster SPOF)
 ┌───────────────────────────────────────────────────────────────────┐
 │  ZFS-Pool local-zfs                 HDD 1 TB                WAN   │
 │  (Single-Disk: VM-Disks + appdata)  /mnt/hdd                     │
 │  └── local-zfs/appdata (50G)  ──►   /mnt/hdd/backrest/...  ──► S3 │
 │        │                            (restic-Repo "hdd")          │
 │        │ NFS-Export                 ▲                             │
 │        ▼                            │                             │
 │   ┌─────────┐   ┌─────────┐   ┌─────────┐                         │
 │   │  cp-1/2/3│   │ worker-1│   │ worker-2│     Backrest (Docker)  │
 │   └─────────┘   └─────────┘   └─────────┘     http://10.0.10.1:9898│
 └───────────────────────────────────────────────────────────────────┘
```

- **Live-Daten** liegen als ZFS-Dataset **auf dem Host** und werden per NFS an
  beide Worker exportiert: Pods failovern zwischen den Workern (RWX – ein
  Deployment/ReplicaSet genügt als Failover), und Backrest sieht die PVC-Daten
  als ganz normale Verzeichnisse.
- **Backrest läuft bewusst auf dem Host, nicht im Cluster**: Das Backup-Werkzeug
  muss das gesicherte System überleben – die Restore-UI braucht man genau dann,
  wenn der Cluster tot ist. Seine Repos/Pläne werden in der Web-UI gepflegt
  (nicht GitOps): neue Platte oder neuer Provider = Repo anlegen + Plan klonen.
- **etcd** (Cluster-Objekte, die nicht im Git liegen – v. a. Secrets) sichert der
  `talos-backup`-CronJob alle 6 h als age-verschlüsselte Snapshots nach S3.

## Bausteine – wer verwaltet was

| Baustein | Ort | Verwaltet durch | Datei |
|---|---|---|---|
| ZFS-Dataset `appdata` (50G refquota) | PVE-Host | Ansible | `metal/10_ansible/tasks/backup-storage.yml` |
| NFS-Export `/etc/exports.d/appdata.exports` | PVE-Host | Ansible | dito |
| Backup-HDD `/mnt/hdd` (fstab, nofail) | PVE-Host | Ansible | dito |
| Backrest (Docker-Container) | PVE-Host | Ansible | `metal/10_ansible/tasks/backrest.yml` |
| `nfs-subdir-external-provisioner` (StorageClass `nfs-client`, Default) | Cluster | Flux | `gitops/platform/nfs-subdir-external-provisioner/` |
| `talos-backup` CronJob (etcd → S3) | Cluster | Flux | `gitops/platform/talos-backup/` |
| S3-Zugang + age-Pubkey (SOPS-Secret) | Cluster | Flux | `gitops/platform/talos-backup/secret.sops.yaml` |
| `kubernetesTalosAPIAccess` (CP-Nodes) | Machine-Config | OpenTofu | `terraform_opentofu/envs/prod/main.tf` |

## Einrichtung (Reihenfolge)

1. **HDD vorbereiten** (einmalig, manuell – zerstört alles auf der Platte):
   ```bash
   mkfs.ext4 /dev/disk/by-id/<hdd>     # UUID danach mit lsblk -f ablesen
   ```
   UUID in `metal/10_ansible/playbook.yml` → `hdd_uuid` eintragen
   (leer lassen = HDD-Schritte werden übersprungen, S3 läuft trotzdem).
2. **Host**: `ansible-playbook playbook.yml --tags storage,backup`
3. **Cluster-Patch**: `tofu apply` in `terraform_opentofu/envs/prod/`
   (rollt `kubernetesTalosAPIAccess` auf die CP-Nodes, kein Reboot nötig).
4. **Secret füllen**: `gitops/platform/talos-backup/secret.sops.yaml`
   (S3-Keys, Bucket, age-Pubkey) und **vor dem Commit** verschlüsseln:
   ```bash
   sops --encrypt --age <age-public-key> --in-place secret.sops.yaml
   ```
   Commit + Push – Flux rollt Provisioner und CronJob aus.
5. **Verifikation Cluster**:
   ```bash
   kubectl get storageclass                       # nfs-client (default)
   kubectl -n talos-backup create job --from=cronjob/talos-backup test
   ```

## Backrest einrichten (Web-UI)

`http://10.0.10.1:9898` – beim ersten Start Instance-ID + Benutzer/Passwort
setzen (UI ist nur an die MGMT-IP gebunden, nie an 0.0.0.0).

**Repos anlegen** ("Add Repo"):

| Repo-Name | URI | Anmerkung |
|---|---|---|
| `hdd` | `/userdata/hdd/backrest/homelab` | lokaler Pfad im Container (Kopie 2) |
| `s3` | `s3:homelab-backups/backrest/appdata` | am Repo env setzen: `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, ggf. `AWS_REGION` (Kopie 3) |

**Pläne anlegen** ("Add Plan") – 3-2-1 = zwei Pläne mit denselben Quellpfaden
(ein Plan = genau ein Repo; Multi-Repo-Pläne sind upstream offen):

| Plan | Repo | Pfade | Schedule | Retention (Vorschlag) |
|---|---|---|---|---|
| `appdata-hdd` | `hdd` | `/userdata/appdata`, `/config` | täglich 02:00 | 7 daily / 4 weekly / 6 monthly |
| `appdata-s3` | `s3` | `/userdata/appdata`, `/config` | täglich 03:00 | 7 daily / 4 weekly / 3 monthly |

`/config` = Backrests eigene Konfiguration – bewusst mit im Plan, damit die
Repos/Pläne nach einem Host-Neuaufbau rekonstruierbar sind. Restic
**verschlüsselt** beide Repos – die Passwörter gehören in den Password-Manager
(siehe Offline-Artefakte). Danach: ersten Backuplauf manuell triggern und die
Logs in der UI prüfen.

Neue Festplatte später? `mounten` (fstab) → `docker-compose.yml` um einen
Volume-Mount ergänzen (Ansible) → Repo anlegen + Plan klonen. Fertig.

## S3-Layout

Ein Bucket, Präfixe ("Ordner") als Struktur:

```text
s3://homelab-backups/
├── backrest/appdata/    # restic-Repo "s3" (PVC-Daten + Backrest-Config)
└── etcd/homelab/        # age-verschlüsselte etcd-Snapshots (talos-backup)
```

Retention für `etcd/` am besten per Bucket-Lifecycle-Regel beim Provider
 setzen (z. B. 90 Tage) – Snapshots sind klein, aber es werden alle 6 h neue.

## Restore

### Dateien / PVC-Daten (regulärer Fall)

Backrest-UI → Plan → Snapshots → Verzeichnis browsen → Restore. Restore-Ziel
ist ein **Container-Pfad**; PVC-Daten gehören nach
`/userdata/appdata/<namespace>-<pvcName>-<pvName>` (so heißen die Ordner des
Provisioners auf dem Share). Vorher prüfen, ob die PVC noch existiert – sonst
liegt der alte Ordner als `archived-<pvName>` herum.

### etcd / Cluster-State

Der Normalfall ist **kein** etcd-Restore: Cluster mit Tofu neu bauen, Flux
bootstrappt aus diesem Repo. Etcd-Snapshots sind für den Fall, dass einzelne
in etcd liegende Objekte (z. B. Secrets, die nie in Git waren) zurückgeholt
werden müssen:

```bash
# Neuesten Snapshot aus S3 ziehen (s5cmd/mc/rclone – beliebig)
s5cmd cp s3://homelab-backups/etcd/homelab/<snapshot>.snap.zst.age .
# Entschlüsseln + entpacken (privater age-Key!)
age -d -i <age-key.txt> <snapshot>.snap.zst.age | zstd -d > etcd.snapshot
# Restore in den Cluster (Talos-Doku: "Disaster Recovery")
talosctl -n <cp-ip> etcd restore etcd.snapshot
```

### Totalverlust (Host weg / Brand)

Reihenfolge: FAI-Install + Ansible (Host) → `tofu apply` (VMs + Cluster) →
Flux-Bootstrap (dieses Repo) → Backrest via Ansible neu aufsetzen → Repos
**verbinden** (bestehende! Backrest findet die alten Snapshots via "Index
Snapshots") → Restore `/userdata/appdata` → Apps starten. Der Cluster selbst
ist Cattle: neu geboren aus Git + Tofu.

## Offline-Artefakte (der kritischste Teil)

**Ohne diese Schlüssel sind alle Backups wertlos.** Password-Manager *und*
physischer Ausdruck (Tresor):

- [ ] restic-Repo-Passwörter (`hdd`, `s3`) – Backrest-UI zeigt sie nur einmal
- [ ] **age private key** – entschlüsselt etcd-Snapshots *und* ist ggf. der
      SOPS-Key für die Flux-Secrets (ohne ihn kann ein neuer Cluster die
      verschlüsselten Secrets im Git nicht mehr lesen!)
- [ ] S3-Zugangsdaten (Access Key/Secret)
- [ ] Tofu-State (`terraform.tfstate` – enthält die Talos-Cluster-PKI; liegt
      außerhalb von Git und muss gesondert gesichert werden)
- [ ] Backrest-Config (`/var/lib/backrest/config` – läuft als Plan-Pfad `/config` mit)

## Grenzen & bewusste Entscheidungen (KISS)

- **Live-Pool ohne Redundanz**: `local-zfs` läuft single-disk auf der Seagate
  ST1000DM003 (VM-Disks *und* `appdata` gemeinsam) – die zweite NVMe (`crypt2`)
  liegt ungenutzt herum. Später denkbar: eigener Pool/Mirror auf der NVMe für
  `appdata` (PVC-Daten per Rest verschieben). Bis dahin gilt: Das Backup ist
  die Redundanz.

- **NFS-Storage ohne Quota-Durchsetzung/Resize**: Das 50G-refquota des Datasets
  ist die harte Grenze – eine PVC kann mehr *anfordern*, aber nicht mehr
  *benutzen*, als da ist.
- **Crash-Konsistenz**: File-Backups einer laufenden Datenbank sind
  crash-konsistent. Datenbank-Apps (Postgres etc.) sollen zusätzlich eigene
  Dump-CronJobs in ihren PVC-Ordner schreiben (z. B. `pg_dump`), die landen dann
  automatisch im Backup. Backrest-Hooks (Pre-Backup-Commands) gehen auch.
- **Backup-Werkzeug außerhalb von GitOps**: bewusst – Restore-Unabhängigkeit
  vor Konsistenz-Ästhetik. Die Host-Seite ist dafür vollständig in Ansible.
- **HDD im selben Gehäuse**: schützt vor Datenverlust/Logik-Fehlern, nicht vor
  Brand/Diebstahl – das macht S3. Wer will, nimmt die HDD rotierend mit (dann
  vorher LUKS, siehe `backup-storage.yml`).
