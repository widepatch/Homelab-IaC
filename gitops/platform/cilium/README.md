---
title: Cilium
description: CNI für den prod-Cluster (Flux-HelmRelease, adoptierter Bootstrap-Release)
---

# Cilium

CNI des Clusters – als **erstes** Platform-Deploy (das Cluster startet
bewusst mit `cluster.network.cni = "none"` via Terraform; bis Cilium lag,
waren alle Nodes `NotReady`).

## Bootstrap-Historie

1. Helm-Install per CLI (`cilium` in `kube-system`), weil Flux-Controller
   auf NotReady-Nodes nicht schedulen können (Henne-Ei).
2. Danach Flux-Bootstrap; die `HelmRelease` hier **adoptiert** den Release
   (gleicher Name/Namespace/Chart/Values → keine Drift). Ab jetzt gilt:
   **Änderungen nur noch über diesen Pfad**, manuelle `helm upgrade` sind
   tabu (driftDetection rollt sie zurück).

## Talos-Besonderheit: `SYS_MODULE` streichen

Talos verweigert `CAP_SYS_MODULE` (Kernel-Module laden) für **alle**
Prozesse, inklusive privileged Pods. Die Default-Capability-Listen des
Cilium-Charts enthalten `SYS_MODULE` in `ciliumAgent` und
`cleanCiliumState` → runc stirbt beim Container-Start mit:

```
unable to apply caps: can't apply capabilities: operation not permitted
```

Fix (offiziell von Cilium für Talos dokumentiert): beide Listen ohne
`SYS_MODULE` – siehe `values` in `helmrelease.yaml`. Symptom war
`Init:CrashLoopBackOff` am `clean-cilium-state`-Init-Container.

## Dateien

| Datei | Zweck |
|---|---|
| `helmrelease.yaml` | HelmRelease (Chart 1.20.6 fix gepinnt, Talos-Caps, driftDetection) |
| `helmrepository.yaml` | HelmRepository `https://helm.cilium.io` in `flux-system` |

## Day-2

- **Werte ändern**: `helmrelease.yaml` editen → PR → Flux reconciled
  (Rolling-Update der DaemonSets; Cilium verträgt Node-weise Neustarts)
- **Version heben**: `chart.spec.version` bumpen (zusammen mit den
  Upstream-Release-Notes prüfen) – NICHT `latest`
- **Status**: `flux -n kube-system get helmrelease cilium`,
  `kubectl -n kube-system get pods -l k8s-app=cilium`
