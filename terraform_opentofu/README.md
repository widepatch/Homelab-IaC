---
title: Terraform/OpenTofu
description: OpenTofu-Konfiguration für den Homelab
---

# OpenTofu

OpenTofu kommt aus der devbox (`opentofu@1.12.5`, gepinnt in `devbox.json`).

## Provider-Pin

`versions.tf` pinnt `bpg/proxmox` exakt auf **0.127.0** (Latest zum Zeitpunkt
der Einrichtung, 2026-12-27) und `required_version` auf die devbox-Version.
Keine Float-Ranges (`>=`, `~>`) – Versionsupdates erfolgen bewusst.

`.terraform.lock.hcl` wird committet und fixiert die Provider-Hashes;
`.terraform/`, `*.tfstate*` und `terraform.tfvars` bleiben laut `.gitignore`
lokal.

## Initialisieren

`devbox run` führt Befehle immer im Repo-Root aus, daher für Tofu in die
devbox-Shell wechseln:

```bash
devbox shell
cd terraform_opentofu
tofu init
tofu validate
```

Ohne Shell: `devbox run -- bash -c 'cd terraform_opentofu && tofu init'`

## Provider aktualisieren

1. Latest prüfen: `https://registry.terraform.io/providers/bpg/proxmox/latest`
   (oder `curl -s https://registry.terraform.io/v1/providers/bpg/proxmox`)
2. `version` in `versions.tf` auf die neue fixe Version setzen
3. `tofu init -upgrade` – schreibt `.terraform.lock.hcl` neu
4. `tofu validate` und `tofu plan`
