## Was & Warum

<!-- Kurz: Was ändert der PR, warum ist er nötig? Bei Infra-Änderungen:
     Begründung + angestrebte Auswirkung. -->

## Art

<!-- Eines: feature / fix / docs / chore / refactor -->

## Checkliste

- [ ] Branch-Naming `<type>/<slug>` (siehe [DEVELOPMENT.md](docs/DEVELOPMENT.md))
- [ ] Commits: Conventional Commits (`type[scope]: Aussage`, Warum in den Body)
- [ ] Kingfisher lokal grün (devbox shell – Pre-Commit-Hook lief)
- [ ] Doku aktualisiert (README / ADR / Runbook – Regeln: [docs/DOKUMENTATION.md](docs/DOKUMENTATION.md))
- [ ] Infra-Änderungen: `tofu validate` / `tofu plan` geprüft; Pins bewusst
      gehoben (Versionsmatrix in `terraform_opentofu/TODO.md`)
- [ ] Secrets: keine Klartext-Secrets; GitOps-Secrets via SOPS verschlüsselt
