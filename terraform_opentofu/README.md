---
title: Terraform/OpenTofu
description: OpenTofu-Konfiguration für den Homelab
---

# OpenTofu

OpenTofu kommt aus der devbox (`opentofu@1.12.5`, gepinnt in `devbox.json`).

## Struktur (Env-Roots, seit 2026-12-28)

```
terraform_opentofu/
├── modules/talos_vm/    # geteiltes VM-Modul (alle Talos-VM-Defaults gekapselt)
├── envs/prod/           # Root-Modul des ECHTEN Clusters (3 CP + 2 Worker) + Runbook
├── envs/{dev,demo}/     # spätere Env-Roots (eigene States, VM-IDs 201+/301+)
├── scripts/             # trust-pve-ca.sh, fetch-provider-docs.py, fetch-talos-release.sh
└── TODO.md              # Design-Entscheidungen, Versionsmatrix, verifizierte Fakten
```

Jede Env ist ein eigener Tofu-Root (eigenes `init`/`plan`/`apply`, eigene
Lockfile). Design-Begründung und Runbook: [envs/prod/README.md](envs/prod/README.md).

## Provider-Pins

Gepinnt exakt, keine Float-Ranges (`>=`, `~>`) – Versionsupdates erfolgen
bewusst. Pins liegen pro Env in `envs/<env>/versions.tf`.

| Baustein | Pin | Hinweis |
|---|---|---|
| OpenTofu | `= 1.12.5` | devbox |
| `bpg/proxmox` | `0.127.0` | |
| `siderolabs/talos` | `0.12.0` | **embeded Talos-SDK v1.14.0 als Config-Contract** |

Zentrale Erkenntnis (Details in [TODO.md](TODO.md) → Versionsmatrix): der
Talos-Provider generiert Machine-Configs im Schema seiner eingebetteten
SDK-Version – daraus folgt die Cluster-Matrix **Talos v1.14.9 /
Kubernetes v1.37.0 / Contract `v1.14`**. Für Talos 1.15 (K8s 1.38) erst den
stable Provider-Release abwarten, dann alle Pins gemeinsam heben.

`.terraform.lock.hcl` wird pro Env committet und fixiert die Provider-Hashes;
`.terraform/`, `*.tfstate*` und `terraform.tfvars` bleiben laut `.gitignore`
lokal.

## Initialisieren

`devbox run` führt Befehle immer im Repo-Root aus, daher für Tofu in die
devbox-Shell wechseln (Root-Modul ist `envs/prod`):

```bash
devbox shell
cd terraform_opentofu/envs/prod
tofu init
tofu validate
```

Ohne Shell: `devbox run -- bash -c 'cd terraform_opentofu/envs/prod && tofu init'`

## Zugriffsmodell (Resource Pools + ACL)

Die Trennung läuft über **Pools und ACLs**, nicht über Rechte auf `/`:

| Account | ACL | Sieht / darf |
|---|---|---|
| `root@pam` (Webinterface) | `Administrator` auf `/` | alle VMs, alle Pools, auch `terraform@pve!tofu` |
| `terraform@pve!tofu` (OpenTofu) | `Terraform` auf `/pool/tofu`, `TofuInfra` auf Storage/Node | nur VMs im Pool `tofu` |
| `brother@pve` (optional) | `BrotherVM` auf `/pool/brother` | nur VMs im Pool `brother` |

Wichtig dabei:

- PVE-ACLs sind **additiv** entlang des Baums. Wer `VM.Audit` auf `/` hat, sieht
  alle VMs – deshalb bekommt kein Automatisierungs- oder Gast-Account Rechte auf `/`.
  `Sys.Audit` auf `/nodes/homelab` ist dagegen unkritisch (kein `VM.Audit`).
- Jede von OpenTofu verwaltete VM muss `pool_id = "tofu"` bekommen (siehe `TODO.md`),
  sonst greift die Pool-ACL nicht.
- Pools trennen **nur Sichtbarkeit und Berechtigungen**, keine CPU/RAM/Netzwerk.
  Für harte Grenzen: VM-Limits, Storage-Quota, VLAN + Firewall.
- `root@pam` darf immer alles und kann die Trennung jederzeit aufheben.

## Verbindung zum Proxmox-Host (`10.0.10.1:8006`)

Der PVE-Host nutzt ein selbstsigniertes Cluster-Zertifikat
(`CN=homelab.fritz.box`, SAN u. a. `10.0.10.1`, `homelab`), dessen CA nicht im
System-Trust-Store liegt – daher `curl: (60) unable to get local issuer certificate`.
Statt `insecure = true` wird die **PVE-Root-CA lokal vertraut** (kein root auf dem
Client nötig):

1. **Pools, Rollen und API-Token auf dem Homelab anlegen** (einmalig, als `root@pam`):

   ```bash
   # Pools als ACL-Ankerpunkte
   pveum pool add tofu
   pveum pool add brother

   # Rollen: VM-Rechte und Infra-Rechte getrennt
   # VM.Config.HWType: machine/scsihw/tablet beim VM-Create (PVE prüft jeden
   #   Config-Key einzeln gegen /vms/<vmid>!); VM.PowerMgmt: Provider startet
   #   die VMs nach dem Create und stoppt sie bei Destroy;
   #   Pool.Allocate/Pool.Audit: Pool-Mitgliedschaft schreiben/lesen (Provider
   #   verwaltet pool_id – ohne Audit liest er sie als null -> Delta-Loop!)
   pveum role add Terraform -privs "VM.Allocate,VM.Audit,VM.Console,VM.Config.CDROM,VM.Config.CPU,VM.Config.Disk,VM.Config.HWType,VM.Config.Memory,VM.Config.Network,VM.Config.Options,VM.PowerMgmt,Pool.Allocate,Pool.Audit"
   pveum role add TofuInfra -privs "Datastore.Allocate,Datastore.AllocateTemplate,Datastore.AllocateSpace,Datastore.Audit,Sys.Audit,Sys.AccessNetwork,SDN.Audit,SDN.Use"
   pveum role add BrotherVM -privs "VM.Audit,VM.Console,VM.PowerMgmt,VM.Snapshot"

   # OpenTofu: User + Token (ohne Login-Passwort)
   pveum user add terraform@pve
   pveum user token add terraform@pve tofu --privsep=1

   # VM-Rechte NUR auf den eigenen Pool (kein VM.Audit auf /)
   pveum aclmod /pool/tofu -user terraform@pve -role Terraform
   pveum aclmod /pool/tofu --tokens 'terraform@pve!tofu' -role Terraform

   # VM-IDs VORAB autorisieren: PVE prüft die Config-Keys beim Create gegen
   # /vms/<vmid>, BEVOR die VM Pool-Member wird -> die Pool-ACL greift dort
   # noch nicht. ACLs auf /vms/<id> gelten auch für noch nicht existierende
   # IDs ("pre-authorization"). CAVEAT: PVE räumt sie beim VM-Destroy ab ->
   # nach `tofu destroy` einmal neu vergeben, sonst scheitert das Re-Apply!
   for id in 101 102 103 104 105; do
     pveum aclmod /vms/$id -user  terraform@pve  -role Terraform
     pveum aclmod /vms/$id --tokens 'terraform@pve!tofu' -role Terraform
   done

   # SDN: PVE 9 behandelt Linux-Bridges als SDN-Objekte – das Anhängen von
   # NICs an Bridge 'mgmt' verlangt SDN.Use auf der Zone
   pveum aclmod /sdn/zones/localnetwork/mgmt -user  terraform@pve  -role TofuInfra
   pveum aclmod /sdn/zones/localnetwork/mgmt --tokens 'terraform@pve!tofu' -role TofuInfra

   # Storage-/Node-Rechte gezielt auf die Objekte (nicht auf /)
   # local        = ISOs (dir auf sdb), local-zfs = VM-Disks (ZFS-Pool auf sda)
   pveum aclmod /storage/local     -user terraform@pve -role TofuInfra
   pveum aclmod /storage/local     --tokens 'terraform@pve!tofu' -role TofuInfra
   pveum aclmod /storage/local-zfs -user terraform@pve -role TofuInfra
   pveum aclmod /storage/local-zfs --tokens 'terraform@pve!tofu' -role TofuInfra
   pveum aclmod /nodes/homelab     -user terraform@pve -role TofuInfra
   pveum aclmod /nodes/homelab     --tokens 'terraform@pve!tofu' -role TofuInfra

   # Optional: Bruder sieht/bedient nur seine VMs (Start/Stop/Konsole/Snapshots)
   pveum user add brother@pve
   pveum aclmod /pool/brother -user brother@pve -role BrotherVM

   pveum user token permissions terraform@pve tofu
   ```

   > **Hinweis:** `pveum` liegt auf dem Host unter `/usr/sbin/` – als
   > normaler User immer `sudo pveum …` aufrufen (der User-PATH enthält
   > `/usr/sbin` nicht). Und: Die Pool-ACL allein reicht für den
   > VM-Create **nicht** (siehe `/vms/<id>`-Block oben) – beides zusammen
   > ist das funktionierende Modell, verifiziert 2026-12-28 per
   > API-Lifecycle-Test.

   Was die Befehle tun:

   - `pveum pool add` – legt die Pools `tofu` und `brother` als ACL-Ankerpunkte an;
     Freigaben gelten dann für alle VMs im jeweiligen Pool.
   - `pveum role add Terraform` – VM-Rechte (inkl. `VM.Allocate` für das Anlegen
     **im Pool** via `pool_id = "tofu"`), aber ohne Rechte auf `/`.
   - `pveum role add TofuInfra` – Storage-/Node-/SDN-Rechte für ISO-Download
     (`Datastore.AllocateTemplate` auf `/storage/local` + `Sys.AccessNetwork` auf
     `/nodes/homelab`), VM-Disks (`Datastore.AllocateSpace` auf `/storage/local-zfs`)
     und Node-/Bridge-Abfragen. `Sys.AccessNetwork` auf dem Node genügt seit PVE 8.2
     für `download-url`, statt `Sys.Modify` auf `/` zu vergeben.
   - `pveum user add` – legt eigene PVE-User ohne Login-Passwort an. `terraform@pve`
     wird nur per API-Token genutzt; für `brother@pve` muss für die Webinterface-
     Anmeldung noch ein Passwort gesetzt werden (`pveum user passwd brother@pve`
     als `root@pam`) oder er kommt aus einem LDAP-/OIDC-Realm.
   - `pveum user token add --privsep=1` – erstellt das API-Token `tofu` mit **Privilege
     Separation** (PVE-9-Default): wirksame Rechte = Schnittmenge aus User- und Token-ACL,
     das Token erbt also nicht automatisch alle User-Rechte.
   - `pveum aclmod ... --tokens ...` – gibt dem Token explizit dieselben Rollen auf
     Pool/Storage/Node; erst damit darf es die für OpenTofu nötigen Operationen ausführen.
   - `pveum user token permissions` – zeigt die effektiven Rechte des Tokens zur Kontrolle.

   Das Token-Secret wird nur einmal angezeigt und **nie** ins Repo geschrieben.
   Rechte für spätere Schritte (ISO-Download, VMs) siehe `TODO.md`.

   > **Migration von der alten `/`-Freigabe:** Falls `terraform@pve` bzw. das Token
   > vorher schon Rechte auf `/` hatte, müssen diese entfernt werden (sonst sieht
   > OpenTofu weiterhin alle VMs, da PVE-ACLs additiv sind):
   >
   > ```bash
   > pveum acldel / -user terraform@pve -role Terraform
   > pveum acldel / --tokens 'terraform@pve!tofu' -role Terraform
   > ```

2. **CA importieren** (Token nur in die lokale Shell, nicht committen):

   ```bash
   export PROXMOX_VE_API_TOKEN='terraform@pve!tofu=<secret>'
   ./scripts/trust-pve-ca.sh
   ```

   Das Skript holt `pve-root-ca.pem` einmalig per API (mit `-k`) über
   `/nodes/homelab/certificates/info`, legt sie unter
   `~/.local/share/ca-certificates/` ab und baut ein Bundle aus System-CAs +
   PVE-CA. Die devbox exportiert bei Start automatisch `SSL_CERT_FILE` und
   `CURL_CA_BUNDLE` auf dieses Bundle; `provider.tf` verifiziert TLS regulär
   (`insecure` bleibt `false`).

3. **Verbindung prüfen**:

   ```bash
   devbox shell
   cd terraform_opentofu/envs/prod
   tofu init && tofu validate && tofu plan
   ```

   `provider.tf` (in `envs/prod/`) enthält `data "proxmox_version" "pve"` als
   Connection-Check; `tofu plan` liest die PVE-Version über TLS und
   authentifiziert mit dem Token.

> **Hinweis zum Endpoint:** Das aktuelle Zertifikat enthält *nicht*
> `homelab.lab.bruell.tech`. Bis das Host-Zertifikat erneuert wird, muss der
> Endpoint `https://10.0.10.1:8006/` bleiben (in `variables.tf`).

## Provider aktualisieren

1. Latest prüfen: `https://registry.terraform.io/providers/bpg/proxmox/latest`
   (oder `curl -s https://registry.terraform.io/v1/providers/bpg/proxmox`)
2. `version` in `versions.tf` auf die neue fixe Version setzen
3. `tofu init -upgrade` – schreibt `.terraform.lock.hcl` neu
4. `tofu validate` und `tofu plan`
5. LLM-Docs neu generieren: `python3 scripts/fetch-provider-docs.py`

## Talos-Latest-Version & ISO-Download

Talos-Releases liegen auf GitHub unter `siderolabs/talos`. Das Latest-Tag per
Redirect auflösen (ohne API-Rate-Limit):

```bash
TAG=$(curl -fsSI -o /dev/null -w '%{redirect_url}' \
  https://github.com/siderolabs/talos/releases/latest | awk -F/ '{print $NF}')
echo "$TAG"   # v1.15.0 (Stand 2026-12-27)
```

Äquivalent über die GitHub-API (unauthentifiziert 60 Requests/h):

```bash
curl -sS https://api.github.com/repos/siderolabs/talos/releases/latest | jq -r .tag_name
```

Aus dem Tag folgt die Asset-Basis
`BASE="https://github.com/siderolabs/talos/releases/download/${TAG}"` mit:

| Asset | URL |
|---|---|
| ISO amd64 | `${BASE}/metal-amd64.iso` |
| ISO arm64 | `${BASE}/metal-arm64.iso` |
| Checksums | `${BASE}/sha256sum.txt` (auch `sha512sum.txt`, `.bundle`-Signaturen) |
| `talosctl` | `${BASE}/talosctl-linux-amd64` |

Ohne vorheriges Tag geht der Download auch als Kurzform
`https://github.com/siderolabs/talos/releases/latest/download/metal-amd64.iso`
(302 auf die Tag-URL). **Stolperstein:** Ältere Anleitungen nennen
`talos-linux-amd64.iso` – dieser Asset-Name existiert nicht (404), korrekt ist
`metal-amd64.iso`.

`scripts/fetch-talos-release.sh` löst Tag, ISO-URL und SHA-256 in einem Schritt
auf und erlaubt das Pinnen einer konkreten Version:

```bash
scripts/fetch-talos-release.sh                          # Latest (v1.15.0)
scripts/fetch-talos-release.sh --version v1.15.0 --arch arm64
```

Für OpenTofu **Version + Checksum fix pinnen** (Defaults in
`envs/prod/variables.tf`), nicht `latest` in die Konfiguration schreiben –
sonst tauscht sich das ISO bei jedem neuen Release unbemerkt aus.

**Gepinnt in prod ist `v1.14.9`** – NICHT das aktuellste v1.15.0: Der
Talos-Provider 0.12.0 embeded Talos-SDK v1.14.0 als Config-Contract, und die
Config-Generierung muss zur installierten Minor-Line passen (TODO.md →
Versionsmatrix). Geprüfte Werte für `v1.14.9` / `metal-amd64.iso`
(SHA-256 aus dem Release-`sha256sum.txt` verifiziert):

```hcl
# entspricht envs/prod/main.tf (dort generisch aus var.talos_version gebaut)
resource "proxmox_download_file" "talos_iso" {
  content_type       = "iso"
  datastore_id       = "local"
  node_name          = "homelab"
  file_name          = "talos-v1.14.9-metal-amd64.iso"
  url                = "https://github.com/siderolabs/talos/releases/download/v1.14.9/metal-amd64.iso"
  checksum           = "925a5a76633d9012f80a35d031c1a3dc0ac5fd106e8b21adc9c5ea9b36edb6aa"
  checksum_algorithm = "sha256"
}
```

Referenzwerte v1.15.0 (falls später der Provider-Release nachzieht):
`metal-amd64.iso`, 361.050.112 Bytes, SHA-256
`ded06c1535c06864770e95b3bc3dfa7238db5b50fc8dab8253becd6a8d3232e8`
(gegen `sha256sum.txt` und `sha512sum.txt` verifiziert; v1.15.0 paart mit
Kubernetes 1.38.0).

Lokal prüfen:

```bash
curl -fsSL "${BASE}/sha256sum.txt" -o /tmp/opencode/sha256sum.txt
(cd /tmp/opencode && grep ' metal-amd64.iso$' sha256sum.txt | sha256sum -c -)
```

Für angepasste Images (Kernel-Args, Extensions) erzeugt die
[Talos Factory](https://factory.talos.dev/) eine eigene Image-ID/URL; für den
Standard-ISO-Boot auf Proxmox reicht das GitHub-Asset.

## LLM-freundliche Provider-Docs

Die Registry-Webseite ist JavaScript-gerendert und bietet **kein `llms.txt`**
(ein `/llms.txt`-Aufruf liefert nur die HTML-SPA). Die Docs liegen aber als
Roh-Markdown in der öffentlichen Registry-API – versionsgenau zur gepinnten Version
und byte-identisch zu `docs/` im Provider-Repo:

```bash
# 1. Index + Doc-IDs (Latest ohne Version, oder fix wie hier: 233 Docs für 0.127.0)
curl -s https://registry.terraform.io/v1/providers/bpg/proxmox/0.127.0

# 2. Inhalt einer Seite als Markdown (data.attributes.content)
curl -s https://registry.terraform.io/v2/provider-docs/15346040   # virtual_environment_vm

# 3. Nur der Markdown-Text, ohne JSON-Wrapper
curl -s https://registry.terraform.io/v2/provider-docs/15346040 | jq -r '.data.attributes.content'
```

Äquivalent direkt aus dem GitHub-Tag:
`https://raw.githubusercontent.com/bpg/terraform-provider-proxmox/v0.127.0/docs/resources/virtual_environment_vm.md`

`scripts/fetch-provider-docs.py` lädt damit alle Docs der in
`envs/prod/versions.tf` gepinnten Version (seit dem Env-Root-Umbau; der
frühere Root-`versions.tf` existiert nicht mehr) in den lokalen
(gitignorierten) Cache:

```bash
python3 scripts/fetch-provider-docs.py          # 0.127.0 aus versions.tf
python3 scripts/fetch-provider-docs.py --latest # neueste Version auflösen
python3 scripts/fetch-provider-docs.py --full   # + llms-full.txt (ca. 800 KB)
```

Ergebnis unter `.llm-docs/proxmox/0.127.0/`:

- `llms.txt` – kompakter Index aller Seiten nach Kategorie (Resources,
  Data Sources, Guides, Overview)
- `docs/<kategorie>/<slug>.md` – die echten Markdown-Dateien (~1,3 MB)
- `llms-full.txt` – optional alle Docs in einer Datei zum Durchsuchen

Für Agenten mit MCP-Anbindung liefert der offizielle HashiCorp
`terraform-mcp-server` (Toolset `registry`: `get_provider_details`,
`resolve_provider_doc_id`) exakt dieselben Markdown-Inhalte aus der Registry-API.
