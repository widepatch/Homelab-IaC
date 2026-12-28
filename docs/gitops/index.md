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
│   └── kustomization.yaml         # Liste: was gehört zur Platform (cilium zuerst!)
└── README.md
```

## Was ist das alles?

Das Homelab wird per **GitOps** verwaltet: Flux läuft im Cluster, schaut regelmäßig in dieses Repo und sorgt dafür, dass der Cluster **genau so aussieht wie hier beschrieben**.

Der Ablauf beim ersten Start (Bootstrap):

1. Flux wird installiert (`clusters/prod/flux-system/`) und verbindet sich mit diesem Repo.
2. `platform.yaml` zeigt Flux auf den Ordner `platform/`.
3. Flux installiert Cilium (Netzwerk) – das muss zuerst kommen, sonst können Pods nicht miteinander reden.

**Kurz gesagt:** Der Zustand dieses Ordners = der Zustand des Clusters. Etwas ändern? Datei anpassen, committen, pushen – Flux erledigt den Rest. Kein manuelles `kubectl apply` nötig.
