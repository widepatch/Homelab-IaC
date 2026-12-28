---
title: Envs
description: Eine Env = ein OpenTofu-Root-Modul mit eigenem State
---

# Envs

Jedes Verzeichnis hier ist ein **eigenständiges OpenTofu-Root-Modul** mit
eigenem State und eigener `.terraform.lock.hcl` (wird pro Env committet):
eigene `tofu init`/`plan`/`apply`-Aufrufe, getrennte Destroy-Blasen.

| Env | Status | Zweck |
|---|---|---|
| `prod` | **aktiv** | Der eine echte Cluster (3 CP + 2 Worker) auf dem Metal-Host |
| `dev` | Platzhalter | Zukünftiger Spielgarten-Cluster (VM-ID-Bereich z. B. 201+) |
| `demo` | Platzhalter | Zukünftige Recruiter-Demo (VM-ID-Bereich z. B. 301+) |

Gemeinsame Logik liegt in [`../modules/`](../modules/README.md) und wird per
`source = "../../modules/<name>"` eingebunden.

## Konventionen

- **Versionen pro Env pinnen** (`versions.tf`), Bewusst-Update nach der
  Versionsmatrix in [`../TODO.md`](../TODO.md). Provider-SDK-Contract des
  Talos-Providers muss zur Talos-Minor-Line passen!
- **VM-IDs ausreißerfrei vergeben**: prod 101–105, dev 201+, demo 301+;
  600 ist die Windows11-VM des Hosts.
- Keine Secrets in den Root-Modulen: Token via Env-Vars, Zugänge via
  sensitive Outputs (`*.talosconfig*`/`*.kubeconfig*` sind gitignored).
- Runbook je Env in dessen README (für `prod` vollständig, für künftige Envs
  beim Anlegen aus `prod` ableiten).
