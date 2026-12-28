---
title: 'ADR-0001: Trunk-basierte Entwicklung'
description: Git-Strategie – trunk-based statt GitFlow
---

# ADR-0001: Trunk-basierte Entwicklung

- **Status:** accepted
- **Datum:** 2026-12-28

## Kontext

Ein Admin, ein Homelab. Flux CD reconciled den `trunk`-Branch dieses Repos
(`gitops/clusters/prod`) – der Branch ist Deploy-Trigger und Quelle der
Wahrheit zugleich. Die Historie wächst über kleine PRs (#1–#7), Kingfisher
scannt Commits lokal (Pre-Commit-Hook) und in CI (PR-Gate, wöchentlicher
Vollhistorie-Audit). Benötigt wird eine verbindliche Git-Strategie, die
Secret-Disziplin erzwingt und Review-Arbeit klein hält.

## Entscheidung

**Trunk-basierte Entwicklung mit PR-Gate auf `trunk`.** Kurzelebige
`<type>/<slug>`-Branches, Conventional Commits, PR-Pflicht inkl. Admins
(Branch Protection), Merge als Merge-Commit, Branch nach Merge löschen.
Kein GitFlow, keine Release-Branches. Details:
[DEVELOPMENT.md](../DEVELOPMENT.md).

## Alternativen (und warum verworfen)

| Option | Warum verworfen |
|---|---|
| GitFlow (develop/release/hotfix) | Overhead für eine Person: Merge-Kaskaden ohne Nutzen; es gibt keine Release-Artefakte (Infra deployt Flux aus dem Git, nicht aus Paketen); `develop` wäre ein zweiter, driftender Quasi-trunk, den Flux zusätzlich nicht ansieht |
| Direktcommits auf `trunk` | umginge das Kingfisher-PR-Gate und die Branch Protection; keine Review-/Revert-Einheit; Historie wäre schwerer zu lesen |
| Trunk + versionierte Tags als „Releases" | kein eigenständiges Branching-Modell; Tags als Meilenstein-Marker (z. B. „cluster prod live") sind jederzeit ergänzbar, ohne den Workflow zu brechen – bewusst zurückgestellt |

## Konsequenzen

- Jede Änderung läuft durch PR + Kingfisher-Status-Check (erzwungen, auch
  für Admins)
- PRs bleiben klein und fokussiert; betroffene Doku reist im selben PR
- Flux hat genau eine Quelle (`trunk`); Rollback = Revert-PR, kein
  Branch-Chaos
- Kurzlebige Branches erfordern Disziplin beim Aufräumen (lokal + remote)
