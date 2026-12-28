---
title: Homelab (IaC) – Handbuch
description: Gesamtdokumentation – Bare-Metal-Host, Proxmox, Talos-Kubernetes via OpenTofu, FluxCD-GitOps
---

# Homelab – Handbuch

Infrastructure-as-Code für den Homelab-Metal-Host, gerendert aus den READMEs
des Repos ([widepatch/Homelab-IaC](https://github.com/widepatch/Homelab-IaC)).
Konzept und Regeln dieser Dokumentation:
[Dokumentationsstruktur](DOKUMENTATION.md).

## Schichten

```
Bare Metal   Supermicro, Debian 13 (LUKS+Btrfs), PVE 9, NAT+dnsmasq    → metal/
Cluster      Talos v1.14 (3 CP + 2 Worker als PVE-VMs), K8s v1.37      → terraform_opentofu/
GitOps       Flux CD (trunk), Cilium, SOPS+age; geplant: Keycloak …    → gitops/
```

## Status (2026-12-28)

| Bereich | Stand |
|---|---|
| Metal-Host | ✅ installiert, PVE 9 läuft |
| Talos-Cluster `prod` |️ 5 VMs, Nodes Ready, `talosctl health` grün |
| GitOps | ✅ Flux bootstrap auf `trunk`, Cilium (HelmRelease adoptiert), SOPS+age E2E verifiziert |
| Platform | 🔜 cert-manager, Keycloak, Envoy Gateway, Observability |

## Wo finde ich was?

| Thema | Seite |
|---|---|
| Host-Hardware, Storage, Backup-Strategie | [Metal Host](metal/README.md) |
| Platten, SMART, Entsorgung | [Festplatten & SMART](metal/Festplatten.md) |
| Bare-Metal-Installation (FAI-ISO) | [Installation](metal/00_install/README.md) |
| Cluster-Aufbau mit OpenTofu | [OpenTofu-Überblick](terraform_opentofu/README.md) |
| Betrieb des prod-Clusters (Day-2) | [prod-Runbook](terraform_opentofu/envs/prod/README.md) |
| Offene Schritte & verifizierte Fallen | [Arbeitsstand (TODO)](terraform_opentofu/TODO.md) |
| Platform-Komponenten & Secrets | [GitOps Platform](gitops/platform/README.md) |
| Entscheidungen (ADRs) | [ADR-Index](adr/index.md) |
