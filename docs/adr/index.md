---
title: Entscheidungen (ADRs) – Format & Index
description: Architecture Decision Records – Format, Regeln und Index aller Entscheidungen
---

# Entscheidungen (ADRs)

ADRs dokumentieren **Warum-Entscheidungen**: Kontext, Alternativen,
Konsequenzen. Sie sind append-only – eine revidierte Entscheidung bekommt eine
neue Nummer und markiert die alte als `superseded`.

Format-Vorlage: [0000-vorlage.md](0000-vorlage.md) · Regeln und Zuordnung:
[Dokumentationsstruktur](../DOKUMENTATION.md)

## Index

| Nr. | Entscheidung | Status |
|---|---|---|
| 0001 | [Trunk-basierte Entwicklung](0001-trunk-basierte-entwicklung.md) | accepted |

### Noch rückzudokumentieren (gereift, aber noch keine ADR)

Aus `terraform_opentofu/TODO.md` (Stand 2026-12-28):

- CNI `none` + Cilium als erstes Platform-Deploy
- Topologie 3 CP + 2 Worker von Anfang an
- SOPS + age statt OpenBao für GitOps-Secrets
- Env-Root-Layout `envs/<env>/` + geteilte `modules/`
- Full-IaC-Bootstrap mit `siderolabs/talos`-Provider (inkl. Trade-off
  Cluster-Secrets im lokalen State)
