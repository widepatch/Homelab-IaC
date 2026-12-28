# Homelab (IaC)

Bare-Metal-Host (Debian 13 / PVE 9), Talos-Kubernetes via OpenTofu, FluxCD-GitOps.

**Dokumentation:** [`docs/`](docs/index.md) – lokal ansehen mit `uv run zensical serve`.

## Repository-Layout

| Pfad                        | Inhalt                                    | Doku                 |
| --------------------------- | ----------------------------------------- | -------------------- |
| `metal/`                    | Bare-Metal-Host (FAI-Install, Ansible)    | `docs/metal/`        |
| `terraform_opentofu/`       | Talos-VMs auf PVE (OpenTofu)              | `docs/kubernetes/`   |
| `gitops/`                   | FluxCD (platform, apps, clusters)         | `docs/gitops/`       |
| `docs/`                     | Zentrale Doku (MkDocs/Zensical-Site)      | –                    |
