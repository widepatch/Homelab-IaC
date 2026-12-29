# GitOps – Ordnerstruktur

## Überblick

```text
gitops/
├── clusters/
│   └── prod/                      # Definitionen für den Produktions-Cluster
│       ├── flux-system/           # Flux selbst: Installation + Verbindung zu diesem Repo
│       │   ├── gotk-components.yaml   # Flux-Komponenten (CRDs, Controller)
│       │   ├── gotk-sync.yaml         # Verbindet Flux mit diesem Git-Repo
│       │   └── kustomization.yaml
│       └── platform.yaml          # Sagt Flux: "Bring alles aus platform/ in den Cluster"
├── platform/                      # Basis-Software, die jeder Cluster braucht
│   ├── cilium/                    # Cilium – das Netzwerk im Cluster (CNI)
│   │   ├── helmrelease.yaml       # Installiert Cilium via Helm
│   │   ├── helmrepository.yaml    # Verweis auf den Helm-Chart-Store
│   │   └── kustomization.yaml
│   ├── nfs-subdir-external-provisioner/  # Storage: PVCs als Ordner auf dem Host (NFS)
│   │   ├── namespace.yaml
│   │   ├── helmrelease.yaml       # StorageClass "nfs-client" (Default) via Helm
│   │   ├── helmrepository.yaml
│   │   └── kustomization.yaml
│   ├── talos-backup/              # etcd-Snapshots -> age -> S3 (alle 6 h)
│   │   ├── namespace.yaml
│   │   ├── serviceaccount.yaml    # Talos-ServiceAccount (Rolle os:etcd:backup)
│   │   ├── secret.sops.yaml       # S3-Zugang + age-Pubkey (SOPS-verschlüsselt)
│   │   ├── cronjob.yaml
│   │   └── kustomization.yaml
│   └── kustomization.yaml         # Liste: was gehört zur Platform (cilium zuerst!)
└── README.md
```

## Was ist das alles?

Das Homelab wird per **GitOps** verwaltet: Flux läuft im Cluster, schaut regelmäßig in dieses Repo und sorgt dafür, dass der Cluster **genau so aussieht wie hier beschrieben**.

Der Ablauf beim ersten Start (Bootstrap):

1. Flux wird installiert (`clusters/prod/flux-system/`) und verbindet sich mit diesem Repo.
2. `platform.yaml` zeigt Flux auf den Ordner `platform/`.
3. Flux installiert Cilium (Netzwerk) – das muss zuerst kommen, sonst können Pods nicht miteinander reden.
4. Danach den NFS-Provisioner (Storage: PVCs landen als Ordner auf dem Host) und den etcd-Backup-CronJob.

**Kurz gesagt:** Der Zustand dieses Ordners = der Zustand des Clusters. Etwas ändern? Datei anpassen, committen, pushen – Flux erledigt den Rest. Kein manuelles `kubectl apply` nötig.

→ Die komplette Backup-Architektur (3-2-1: NFS-Storage, Backrest auf dem Host, etcd-Snapshots): [backup.md](backup.md)
