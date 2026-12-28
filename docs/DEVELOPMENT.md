---
title: Entwicklung & Git-Workflow
description: Verbindlicher Workflow – trunk-basiert, Branches, Commits, PRs, Secrets
---

# Entwicklung & Git-Workflow

Verbindlich für alle Änderungen in diesem Repo. Grundentscheidung:
[ADR-0001 – trunk-basierte Entwicklung](adr/0001-trunk-basierte-entwicklung.md).
Doku-Regeln (welche Doku gehört wohin): [DOKUMENTATION.md](DOKUMENTATION.md).

## Überblick

```
Branch <type>/<slug> → Commits (Conventional Commits) → Push →
PR auf trunk → Kingfisher-Check grün → Merge → Branch löschen
```

- **Trunk-basiert:** `trunk` ist die einzige dauerhafte Branch. Flux
  reconciled genau sie (`gitops/clusters/prod`). Keine GitFlow-/
  Release-Branches, keine langlebigen Feature-Branches (Lebensdauer:
  Stunden bis Tage).
- **Kein Direktpush auf trunk:** Branch Protection erzwingt PR + Status-Check,
  ausdrücklich auch für Admins.
- **Kleine, fokussierte PRs** (Historie #1–#7) – sie sind die Review- und
  Revert-Einheit.

## Branches

Naming: `<type>/<kurzer-slug>` (kebab-case, deutsch oder englisch ok).

| Type | Für |
|---|---|
| `feature` | neue Funktionalität (Infra, Platform, Apps) |
| `fix` | Fehlerbehebung |
| `docs` | Dokumentation |
| `chore` | Tooling, Pins, Aufräumen |
| `refactor` | Umbau ohne Verhaltensänderung |

Nach dem Merge: Branch **lokal und remote löschen**
(`gh pr merge --delete-branch` bzw. `git branch -d && git push origin --delete <branch>`).
Gemergte Branches stehen nicht herum – das ist Teil der Strategie, nicht
optional.

## Commits

Conventional Commits: `type[scope]: Kurzaussage`

- `type` wie bei Branches, `scope` optional (Bereich: `sops`, `cilium`,
  `tofu`, `docs`, …)
- Aussage im Imperativ, deutsch ist ok; das **Warum** gehört in den Body,
  nicht in die Titelzeile
- Beispiele aus der Historie: `feat(sops): SOPS + age für GitOps-Secrets
  eingerichtet` · `chore: remove obsolete start.sh scaffolding script (#2)`

## Pull Requests

Template: [PULL_REQUEST_TEMPLATE.md](https://github.com/widepatch/Homelab-IaC/blob/trunk/.github/PULL_REQUEST_TEMPLATE.md)
(Was & Warum, Art, Checkliste) – liegt bewusst außerhalb von `docs/`, der Link
zeigt daher direkt auf GitHub und funktioniert so auf beiden Oberflächen.

- Kingfisher-Status-Check ist Merge-Pflicht (Branch Protection); CI scannt
  die PR-Commits seit der Basis sowie jeden Push auf jede Branch
- Gemergt wird als **Merge-Commit** (erhält die Einzel-Commits und die
  `#N`-Referenz)
- Doku, die der PR betrifft, kommt **in denselben PR** – kein „dokumentiere
  ich später"

## Secrets & Sicherheit

Drei Kingfisher-Ebenen (`kingfisher-bin==2.25.0`, via devbox/uv gepinnt):

| Ebene | Mechanismus |
|---|---|
| Pre-Commit | `.githooks/pre-commit` → `kingfisher scan . --staged` (devbox setzt `core.hooksPath` automatisch) |
| CI/CD | `.github/workflows/kingfisher.yml` – PR/Push-Gate, wöchentlicher Vollhistorie-Audit, SARIF nach Code Scanning |
| Branch Protection | `trunk`: PR-Pflicht + Status-Check, auch für Admins |

Regeln:

1. **Kein Secret wird je committet** – auch nicht „nur temporär". Die Historie
   ist für immer; Rotation ist teurer als Vermeidung.
2. GitOps-Secrets ausschließlich verschlüsselt: SOPS + age – Runbook in
   [gitops/platform/README.md](../gitops/platform/README.md).
3. Zugänge und State (`*.tfstate*`, `*.talosconfig*`, `*.kubeconfig*`,
   `.env`, age-Keys) sind gitignored – Dateien nie umbenennen/verschieben,
   ohne `.gitignore` anzupassen.
4. Im Zweifel vorher scannen:

```bash
devbox run -- kingfisher scan . --no-validate --redact --no-update-check --format toon
devbox run -- kingfisher scan . --no-validate --redact --no-update-check --format json --output findings.json
devbox run -- kingfisher view findings.json   # Viewer: 127.0.0.1:7890
```

Reports und Baseline sind gitignored und verlassen das Repo nicht.

## Versionen & Pins

- Alle Werkzeuge und Artefakte sind gepinnt: `devbox.json` (Tools),
  Versionsmatrix in [terraform_opentofu/TODO.md](../terraform_opentofu/TODO.md)
  (Provider/Talos/K8s), `pyproject.toml` (Docs-Site), HelmReleases (Charts)
- Pins werden **bewusst und zusammen** gehoben – Kernregel der Versionsmatrix:
  die im Talos-Provider eingebettete SDK-Version muss zur Talos-Minor-Line
  passen (Begründung ebenda)

## Doku-Pflicht & Entscheidungen

Jeder PR aktualisiert die Doku, die er betrifft (Checkliste im PR-Template).
Gereifte Entscheidungen (Warum-Fragen mit Alternativen) werden als ADR im
selben PR angelegt: Format und Index: [adr/index.md](adr/index.md).

## Submodule

`metal/00_install/setup` ist ein Submodule (separates Repo
`homelab-install-setup`; enthält die `.env`-Vorlage, echte Secrets bleiben
lokal):

```bash
git clone --recursive <repo-url>    # frischer Clone inkl. Submodule
git submodule update --remote      # Submodule auf Stand bringen
```

## Häufige Abläufe

```bash
# Start einer Änderung
git switch -c <type>/<slug>

# Vor dem Push (Secrets + Build der Doku-Site checken)
devbox run -- kingfisher scan . --no-validate --redact
uv run zensical build --strict

# PR aufmachen und nach Review mergen (Branch löschen nicht vergessen)
gh pr create --base trunk
gh pr merge --merge --delete-branch
```
