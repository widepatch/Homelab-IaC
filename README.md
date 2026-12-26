# Homelab (IaC)

Infrastructure-as-Code für den Homelab-Metal-Host: ein Custom-Installer
(FAI/Debian 13) bringt die Maschine auf, Ansible setzt Proxmox VE 9 obendrauf.

## Struktur

```
Ändert sich fortlaufend. Mach git clone und dann tree im Terminal.
```

## Ablauf (Kurzfassung)

1. **Boot:** `homelab-installer.iso` (FAI live, Debian 13) – Login USER:`installer` PASSWORD:`run`
2. **Live-System:** `bash /usr/local/bin/autoscript.sh` klont das Setup-Repo,
   `.env` aus `.env.example` befüllen (Disks, Passwörter, SSH-Key)
3. **Install:** `sudo bash setup.sh` – **löscht DISK1/DISK2/BOOTDEV**, richtet
   Debian 13 mit LUKS+BTRFS, Netzwerk (MGMT-VLAN 10.0.10.0/24, WAN per DHCP),
   dnsmasq (DHCP/DNS) und SSH-Härtung ein; Boot via rEFInd
4. **Proxmox:** `cd 00_Metal/10_ansible && ansible-playbook playbook.yml -K`
   – zieht das WAN per DHCP, NAT fürs MGMT-VLAN (`--tags nat`), installiert
   PVE 9 (`--tags pve`), WebUI danach: `https://10.0.10.1:8006`

## Secret-Scanning (Kingfisher)

Kingfisher (`kingfisher-bin==2.25.0`, via `uv` in der devbox gepinnt) durchsucht
Working Tree und vollständige Git-Historie nach Secrets:

```bash
devbox run -- kingfisher scan . --no-validate --redact --no-update-check --format toon
devbox run -- kingfisher scan . --no-validate --redact --no-update-check \
  --format json --output findings.json
devbox run -- kingfisher view findings.json   # Viewer: 127.0.0.1:7890
```

Prävention lokal: `.githooks/pre-commit` prüft `kingfisher scan . --staged` vor
jedem Commit (wird beim Öffnen der devbox automatisch per `core.hooksPath`
aktiviert; sonst manuell `git config core.hooksPath .githooks`).

CI/CD: `.github/workflows/kingfisher.yml` (GitHub/Gitea Actions) prüft bei **jedem
Push auf jeden Branch** und bei PRs nur die neuen Commits (`--no-validate
--redact`; Exit 200/205 blockiert) und führt wöchentlich einen Vollhistorie-Audit
aus. `trunk` ist per Branch Protection (PR-Pflicht + Status-Check, auch für Admins)
geschützt. Reports und Baseline sind per `.gitignore` vom Repo ausgeschlossen.

## Zukunftspläne

- **Terraform / OpenTofu** – Proxmox-Ressourcen (VMs, Storages) deklarativ
  provisionieren statt per WebUI
- **Talos** – Kubernetes-Nodes als immutables, ISO-basiertes OS auf
  Proxmox-VMs
- **Kubernetes** – Cluster als Zielplattform für die Workloads
- **FluxCD** – GitOps: der Cluster-Zustand lebt im Repo, Flux synchronisiert

Darüber hinaus plane ich verschiedene Umgebungen und folgende Workloads:

Keycloak (Enterprise tauglich)
OAuth2 Proxy (oder Envoy Gateway mit OIDC-Filter) für Dienste ohne eigenes OIDC/RBAC.
Kubernetes API RBAC via OIDC: recruiter-Gruppe aus Keycloak bekommt eine minimale Role nur im Namespace demo-workloads (get, list, watch – explizit ohne secrets)
OpenBao (Hashi Corp Vault Fork)
Cert-Manager + Gateway API (z. B. Envoy Gateway oder Cilium Gateway API statt altem Ingress)

ArgoCD (native OIDC an Keycloak + RBAC)
Grafana (OIDC an Keycloak)
Prometheus: Eigene, isolierte Instanz im Namespace demo-observability (per Prometheus Operator)2
Recruiter können über ein kleines Web-UI Requests abfeuern, Fehler/Latenz provozieren und in Grafana + ArgoCD live sehen, wie Metriken, Alerts und Self-Healing reagieren.

Offene Fragen:
Wie funktioniert der OAuth2 Proxy?
Wie funktioniert Cert-Manager + Gateway API

Wichtige Grenze: Ein Proxy ersetzt keine App-Autorisierung. Für „Recruiter darf nur demo-workloads lesen“ bleibt Kubernetes API RBAC (OIDC-User/Group aus Keycloak) zuständig.

Alles klar – bei einer reinen Live-ISO (FAI/Debian), die nur lokal beim Booten zur Installation genutzt wird, ist installer / run natürlich unkritisch. Ein kurzer Zusatz in der README (z. B. „nur für die lokale Live-ISO-Konsole“) verhindert trotzdem, dass ein Recruiter beim schnellen Überfliegen stutzt.

!!! Secret aus Repo entfernen !!!
