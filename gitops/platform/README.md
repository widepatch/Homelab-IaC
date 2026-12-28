---
title: Platform
description: Cluster-weite Basis-Services des prod-Clusters
---

# Platform

Vom Flux-Kustomization `platform` (gitops/clusters/prod/platform.yaml)
applizierte Basis-Komponenten. Reihenfolge in `kustomization.yaml` =
Apply-Reihenfolge.

| Komponente | Status | Zweck |
|---|---|---|
| `cilium` | **aktiv** | CNI – MUSS immer zuerst (alles andere hängt am Pod-Netz) |
| `cert-manager` | geplant | TLS-Zertifikate |
| `keycloak` | geplant | SSO/Identität |
| `openbao` | geplant | Secrets-Management |
| `envoy-gateway` | geplant | Ingress/Gateway-API |
| `observability` | geplant | Metrics/Logs/Traces |
