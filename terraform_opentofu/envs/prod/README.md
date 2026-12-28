---
title: prod
description: Root-Modul des echten Talos-Clusters auf dem Metal-Host
---

# prod – Talos-Cluster (3 CP + 2 Worker)

Der eine echte Cluster. Bootstrap läuft komplett über OpenTofu
(`siderolabs/talos`-Provider): VMs, Machine-Configs, Install, etcd-Bootstrap,
kubeconfig – alles aus einem `tofu apply`.

Design, Versionsmatrix und verifizierte Details: siehe
[../../TODO.md](../../TODO.md) (Abschnitte „Design-Entscheidungen" und
„Versionsmatrix").

## Voraussetzungen (einmalig, pro Host)

1. **PVE-API-Token + ACL** – Befehle in
   [../../README.md](../../README.md) (`terraform@pve!tofu`, Rollen
   `Terraform`/`TofuInfra`, ACL u. a. auf `/storage/local-zfs`).
   Dann Env-Vars in der devbox-Shell setzen:

   ```bash
   export PROXMOX_VE_API_TOKEN='terraform@pve!tofu=<secret>'
   export PROXMOX_VE_ENDPOINT=https://10.0.10.1:8006/
   ```

2. **PVE-Root-CA vertrauen**: `../../scripts/trust-pve-ca.sh` (devbox
   exportiert `SSL_CERT_FILE` automatisch).

3. **Storage `local-zfs` anlegen** (ZFS-Pool auf `sda`, per by-id; Details:
   [../../../metal/README.md](../../../metal/README.md), Roadmap Schritt 3):

   ```bash
   zpool create -o ashift=12 local-zfs /dev/disk/by-id/ata-ST1000DM003-1ER162_Z4YE6RSM
   pvesm add zfspool local-zfs -pool local-zfs -content images,rootdir
   # ARC-Deckel (~5 GiB), sonst frisst der ZFS-Cache das RAM:
   echo "$((5*1024*1024*1024))" > /sys/module/zfs/parameters/zfs_arc_max
   ```

4. **Windows11-VM (600) stoppen** – sonst wird der 48-GiB-RAM-Host beim
   gleichzeitigen Start von 5 VMs + Windows zu knapp.

5. **Talos-ISO auf den Host legen** (Host-Prerequisite, gecached – kein
   Bestandteil des Apply und wird von `tofu destroy` NICHT angetastet):

   ```bash
   ../../scripts/push-talos-iso.sh   # idempotent: SHA ok => nichts zu tun
   ```

   Version + SHA256 liest das Skript aus `variables.tf`.

## Apply

```bash
devbox shell
cd terraform_opentofu/envs/prod
tofu init          # erzeugt .terraform.lock.hcl (committen!)
tofu validate
tofu plan          # Connection-Check: liest PVE-Version via TLS + Token
tofu apply
```

Erster Apply dauert realistisch 10–20 Minuten: 5 VM-Starts vom ISO
(Maintenance-Mode, ~1 Min. pro Node), Talos-Installation auf die Disks,
etcd-Bootstrap. Das ISO selbst kommt NICHT aus dem Apply
(`push-talos-iso.sh` vorab, siehe Voraussetzungen). **Wenn ein Node beim Config-Apply noch nicht
fertig gebootet hat** (Rennbedingung ISO-Boot vs. :50000): einfach einmal
erneut `tofu apply` fahren – alle Ressourcen sind idempotent.

## Zugänge abholen (sensitive Outputs, gitignored speichern!)

```bash
tofu output -raw kubeconfig  > ~/.kube/config && chmod 600 ~/.kube/config
tofu output -raw talosconfig > prod.talosconfig && chmod 600 prod.talosconfig
export TALOSCONFIG=$(pwd)/prod.talosconfig

# Achtung: `talosctl health` beschwert sich mit "requires exactly one node"
# wenn die talosconfig alle 5 Nodes enthält – Node-Listen explizit mitgeben:
talosctl -n 10.0.10.11 \
  --control-plane-nodes 10.0.10.11,10.0.10.12,10.0.10.13 \
  --worker-nodes 10.0.10.14,10.0.10.15 health
kubectl get nodes -o wide
```

kubectl (1.37.1) und talosctl (1.14.2) kommen aus der devbox.

## Nach dem Bootstrap: Cilium zuerst!

Das Cluster startet **bewusst ohne CNI** (`cluster.network.cni.name = "none"`
in `main.tf`) – Nodes sind bis zum Cilium-Deploy `NotReady`. Cilium ist
daher das **erste** GitOps-Deploy (`gitops/platform/cilium`), danach
Keycloak/OpenBao/Observability. Eine spätere Flannel→Cilium-Migration wäre
deutlich schmerzhafter als diese kurze NotReady-Phase.

## Day-2

| Operation | Weg |
|---|---|
| Machine-Config-Patch ändern | Datei ändern + `tofu apply` (Roll-Update Node für Node; CP-Upgrades: `tofu apply -parallelism=1`, nie 2 CP parallel – etcd-Quorum!) |
| Kubernetes-Upgrade | `kubernetes_version` bumpen + `tofu apply` → `talos_cluster` läuft Talos' health-gatedes `upgrade-k8s` (komponenten- und node-weise) |
| Talos-OS-Upgrade | `talosctl upgrade -n <IP> --image ghcr.io/siderolabs/installer:vX.Y.Z` (bewusst außerhalb von Tofu; Contract `talos_config_contract` NICHT mit-bumpen) |
| Node skalieren | Eintrag in `nodes`-Map ergänzen + `tofu apply` (neue VM bootet vom ISO und joint automatisch) |
| Aufräumen | `tofu destroy` in diesem Verzeichnis (VMs werden gestoppt + inkl. Disks gelöscht; State vorher sichern – er enthält die Cluster-Secrets!). **Danach** die `/vms/<id>`-ACLs neu vergeben (PVE räumt sie beim Destroy ab; Befehle in [../../README.md](../../README.md)), sonst scheitert das nächste Apply. |

### Versionen bewusst heben (alle zusammen!)

Die Pins in `versions.tf`/`variables.tf` bilden eine zusammengehörige Matrix
(Provider-SDK-Contract ↔ Talos-Minor ↔ K8s):

1. Provider-Release der gewünschten Talos-Line abwarten (z. B. 0.13.0 stable
   für Talos 1.15 / K8s 1.38)
2. `siderolabs/talos` in `versions.tf` heben
3. `talos_config_contract` (z. B. `v1.15`), `talos_version` (z. B. `v1.15.x`),
   `talos_iso_checksum` (neues `sha256sum.txt`), `kubernetes_version` in
   `variables.tf` heben – die Validation in `talos_version` erzwingt die
   Konsistenz
4. OS-Upgrade der Nodes via `talosctl upgrade` (siehe oben), danach K8s-Upgrade
   über den `kubernetes_version`-Bump

## Troubleshooting

- **Nodes hängen im Dashboard auf `STAGE Booting / READY False`** (VGA-Konsole
  der VM): Config wurde angewendet (läuft im RAM vom ISO), aber die Unattended-
  Install kommt nicht durch. Häufigster Grund: falsches Installer-Image – seit
  Talos 1.14 liegt der Installer in der Image Factory
  (`factory.talos.dev/metal-installer/<schematic>:<tag>`), nicht mehr auf
  ghcr.io (Pull-Loop mit 404, tofu zeigt nur ein Timeout). Diagnose:
  `talosctl logs machined -n <IP>` (nach `tofu output -raw talosconfig >
  talosconfig`, `export TALOSCONFIG=$PWD/talosconfig`) – dort sieht man den
  Image-Pull-Retry direkt auf der Node. Auch nützlich:
  `talosctl services`, `talosctl events`, `talosctl dmesg`.
- **ISO-Download schlägt mit Permission-Error fehl**: Rolle `TofuInfra` hat
  `Sys.Audit`/`Sys.AccessNetwork` auf dem Node; falls PVE dennoch `Sys.Modify`
  fordert (Provider-Doc nennt es), gezielt `pveum aclmod /nodes/homelab
  --tokens 'terraform@pve!tofu' -role <Rolle-mit-Sys.Modify>` – niemals auf `/`.
- **Node bleibt im Maintenance-Mode**: PVE-Konsole der VM prüfen (Boot vom ISO
  gekommen? IP-Config-Patch korrekt?), dann `talosctl -n <IP> dmesg`.
- **Bootstrap-Timeout**: `talosctl -n <CP-IP> health --wait`. `talos_cluster`
  wartet bis alle CPs healthy sind; bei etcd-Problemen Konsole/logs von cp-1.
- **Zweite CP startet nicht sauber**: etcd-Quorum-Regel beachten – für
  Wartung: entweder alles an, alles aus, oder exakt EINE CP aus.
