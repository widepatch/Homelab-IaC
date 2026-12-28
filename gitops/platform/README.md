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
| `envoy-gateway` | geplant | Ingress/Gateway-API |
| `observability` | geplant | Metrics/Logs/Traces |

## Secrets (SOPS + age)

Secrets liegen **verschlüsselt im Git** (`*.sops.yaml`, nur `data`/`stringData`
verschlüsselt; Creation-Rules siehe `.sops.yaml` im Repo-Root). Flux entschlüsselt
beim Apply per `decryption.provider: sops` – der age-Private-Key steckt im
Cluster-Secret `sops-age` (Namespace `flux-system`).

Neues Secret anlegen:

```bash
# 1. Secret-Datei anlegen (z. B. gitops/platform/<name>.sops.yaml)
# 2. Verschlüsseln (Recipient kommt aus .sops.yaml):
sops --encrypt --in-place gitops/platform/<name>.sops.yaml
# 3. Datei in kustomization.yaml aufnehmen, Commit + Push (PR)
# 4. Editieren später: sops gitops/platform/<name>.sops.yaml
```

age-Private-Key: `~/.config/sops/age/keys.txt` – **Offline-Kopie im
Password-Manager ist Pflicht** (ohne ihn ist ein Cluster-Neuaufbau nicht
entschlüsselbar).

Cluster-Secret nach einem Cluster-Rebuild einmalig neu anlegen (imperativ,
weil der Key selbst nicht ins Git gehört):

```bash
kubectl create secret generic sops-age --namespace flux-system \
  --from-file=age.agekey=$HOME/.config/sops/age/keys.txt
```

E2E-Verifikation 2026-12-28: Test-Secret verschlüsselt committet → Flux
reconcile → Klartext-Wert im Cluster-Secret, Kustomization Ready; Test-Secret
danach entfernt (Prune bestätigt).
