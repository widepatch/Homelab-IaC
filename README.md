# Homelab (IaC)

Infrastructure-as-Code für den Homelab-Metal-Host: Custom-Installer (FAI/Debian
13), Ansible (PVE 9), OpenTofu (Talos-VMs), FluxCD (GitOps).

## Struktur

```
gitops/             Flux-Layout: clusters (dev/demo/prod), platform, apps
metal/              00_install (FAI-ISO + setup), 10_ansible (PVE 9), Doku
terraform_opentofu/ envs/<env>/ (eigene States) + modules/talos_vm
```

Details: `git clone` + `tree`, sowie die READMEs in den Unterordnern.

## Dokumentation

| Was | Wo |
|---|---|
| Struktur & Regeln (welche Doku gehört wohin) | [docs/DOKUMENTATION.md](docs/DOKUMENTATION.md) |
| Entscheidungen (ADRs) | [docs/adr/index.md](docs/adr/index.md) |
| Doku-Site (Handbuch-View über allen READMEs) | `uv run zensical serve` → <http://127.0.0.1:8000> |

Die Site rendert die READMEs per Symlink-Spiegel – eine Quelle, zwei
Oberflächen (GitHub + Site). Toolchain: Zensical (Nachfolger von Material for
MkDocs), via uv gepinnt (`pyproject.toml`/`uv.lock`).

## Ablauf (Kurzfassung)

| Schritt | Aktion |
|---|---|
| 1. Boot | `homelab-installer.iso` (FAI live) – Login `installer`/`run` (nur lokale Live-ISO-Konsole) |
| 2. Live-System | `bash /usr/local/bin/autoscript.sh` klont Repo; `.env` aus `.env.example` befüllen (Disks, Passwörter, SSH-Key) |
| 3. Install | `sudo bash setup.sh` – **löscht DISK1/DISK2/BOOTDEV**; Debian 13 mit LUKS+BTRFS, MGMT-VLAN `10.0.10.0/24`, WAN per DHCP, dnsmasq, SSH-Härtung |
| 4. Proxmox | `cd metal/10_ansible && ansible-playbook playbook.yml -K` – WAN per DHCP, NAT, PVE 9 → WebUI `https://10.0.10.1:8006` |

## Secret-Scanning (Kingfisher)

`kingfisher-bin==2.25.0` via devbox/uv gepinnt.

| Ebene | Mechanismus |
|---|---|
| Pre-Commit | `.githooks/pre-commit` → `kingfisher scan . --staged` (aktiviert via `core.hooksPath` in der devbox) |
| CI/CD | `.github/workflows/kingfisher.yml` – jeder Push, PRs nur neue Commits, wöchentlicher Vollhistorie-Audit |
| Branch Protection | `trunk`: PR-Pflicht + Status-Check, auch für Admins |

```bash
devbox run -- kingfisher scan . --no-validate --redact --no-update-check --format toon
devbox run -- kingfisher scan . --no-validate --redact --no-update-check --format json --output findings.json
devbox run -- kingfisher view findings.json   # Viewer: 127.0.0.1:7890
```

Reports und Baseline sind gitignored.

## Geplante Workloads

| Komponente | Zweck |
|---|---|
| Keycloak | OIDC-IdP (Enterprise-tauglich) |
| OAuth2-Proxy / Envoy Gateway (OIDC-Filter) | Auth für Dienste ohne eigenes OIDC/RBAC |
| K8s-API-RBAC via OIDC | z. B. Recruiter-Gruppe: minimale Role in `demo-workloads` (get/list/watch, ohne secrets) |
| SOPS + age | GitOps-Secrets: verschlüsselt im Git, Flux entschlüsselt nativ (Kustomization `decryption.provider: sops`) |
| cert-manager + Gateway API | TLS + Routing (Envoy Gateway oder Cilium Gateway API) |
| ArgoCD | GitOps-UI, native OIDC an Keycloak + RBAC |
| Grafana / Prometheus | Observability (OIDC an Keycloak; eigene Instanz per Prometheus Operator) |

Grenze: Ein Proxy ersetzt keine App-Autorisierung – für „Recruiter darf nur
demo-workloads lesen" bleibt Kubernetes-API-RBAC (OIDC-User/Gruppen aus
Keycloak) zuständig.
