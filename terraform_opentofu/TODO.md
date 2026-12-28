# TODO – Talos-Cluster auf Proxmox via OpenTofu

Ziel: Talos-Kubernetes-Nodes als Proxmox-VMs deklarativ mit OpenTofu auf dem
Metal-Host (`10.0.10.1`, PVE 9, MGMT-VLAN `10.0.10.0/24`, DNS `lab.bruell.tech`).

> **Stand 2026-12-28:** Design abgeschlossen, Implementierung weitgehend fertig
> (`modules/talos_vm` + `envs/prod` angelegt, `tofu validate` grün). Dieses
> Dokument ist der kompakte Kontext für weitere Sessions; Ausführliches liegt in
> [README.md](README.md) (Setup, pveum, ISO/Provider-Docs),
> [envs/prod/README.md](envs/prod/README.md) (Runbook, Day-2, Troubleshooting)
> und [2026-12-27-PERSONAL-BARE-METAL-KAI.md](2026-12-27-PERSONAL-BARE-METAL-KAI.md)
> (Host-Ist-Daten, live verifiziert).

## Topologie (beschlossen 2026-12-28)

Direkt **3 CP + 2 Worker** (passt ins RAM-Budget ~29 GiB inkl. ARC, etcd-Quorum
von Anfang an, kein späterer Join-Umbau; toleriert 1 CP-Ausfall). Windows11-VM
(600, 16 GiB) vorher stoppen.

| Node | Rolle | VM-ID | IP (statisch) | vCPU | RAM | Disk |
|---|---|---|---|---|---|---|
| cp-1 | controlplane | 101 | 10.0.10.11 | 2 | 2 GiB | 20 GiB |
| cp-2 | controlplane | 102 | 10.0.10.12 | 2 | 2 GiB | 20 GiB |
| cp-3 | controlplane | 103 | 10.0.10.13 | 2 | 2 GiB | 20 GiB |
| worker-1 | worker | 104 | 10.0.10.14 | 4 | 8 GiB | 40 GiB |
| worker-2 | worker | 105 | 10.0.10.15 | 4 | 8 GiB | 40 GiB |

Netzwerk: Bridge `mgmt` (VLAN 10 untagged) **ohne** `vlan_id`; Gateway/DNS
`10.0.10.1` (dnsmasq); DHCP-Pool `.100–.199`, Nodes statisch `.11–.15`.
**CP-VIP `10.0.10.50`** per Talos-L2-Announcement – seit Talos 1.12 als
eigenständiges `Layer2VIPConfig`-Dokument gepatcht (das alte
`machine.network.interfaces[].vip`-Feld ist im v1.14-Contract entfernt) –
kein Keepalived nötig.

## Design-Entscheidungen (2026-12-28, alle vier gereift)

| Entscheidung | Wahl | Kern-Begründung |
|---|---|---|
| Modul-Layout | Env-Roots `envs/<env>/` + geteilte `modules/` | Jede Env = eigener Root/State; `prod` = echter Cluster, `dev`/`demo` spätere Kopien |
| Topologie | 3 CP + 2 Worker sofort | RAM reicht, Quorum von Anfang an, kein Umbau |
| VM-Storage | `local-zfs` (ZFS-Pool auf `sda`); ISOs → `local` (`sdb`) | `local-lvm` existiert nicht (storage.cfg fehlt); Dünn-Provisioning auf zvols |
| Bootstrap | `siderolabs/talos` Provider, Full-IaC | secrets → Rollen-Configs → apply → `talos_cluster` → kubeconfig aus einem Apply; Trade-off: Cluster-Secrets im lokalen State (ephemeral resources des Providers später evaluieren) |
| CNI | `cluster.network.cni.name = "none"` + Cilium als erstes Deploy | **Entschieden** (Lernwert = Prio): Cilium ist der neue Standard bei großen Cloud-Providern (GKE Dataplane V2, AKS, EKS Anywhere); Nodes bis zum ersten Deploy `NotReady` |

## Versionsmatrix (zentrale Erkenntnis)

**Kernregel: Der Talos-Provider bettet eine Talos-SDK-Version als
Config-Generierungs-Contract (`talos_version`) ein. Diese MUSS zur
Talos-Minor-Line passen** – sonst generiert der Provider Configs im falschen
Schema.

| Baustein | Pin | Hinweis |
|---|---|---|
| OpenTofu | `= 1.12.5` | devbox |
| `bpg/proxmox` | `0.127.0` | |
| `siderolabs/talos` | `0.12.0` | embedded Talos-SDK `v1.14.0` (go.mod verifiziert) |
| Talos ISO/Installer | `v1.14.9` | Latest-Patch der 1.14-Line; ISO-SHA-256 `925a5a76633d9012f80a35d031c1a3dc0ac5fd106e8b21adc9c5ea9b36edb6aa` (aus `sha256sum.txt` verifiziert); ISO = **Host-Prerequisite** via `scripts/push-talos-iso.sh` (Cache, `tofu destroy` fasst es nicht an) |
| Installer-Image | `factory.talos.dev/metal-installer/376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba:v1.14.9` | Seit Talos 1.14 NICHT mehr ghcr.io (dort nur ≤ 1.13.x stable!) – Image Factory, Stock-Schematic (versionsunabhängig); Patch `UnattendedInstallConfig.installer.image` |
| Kubernetes | `v1.37.0` | Default-Pairing von Talos 1.14 |
| Contract in Config | `v1.14` | minor genügt; Installer-Patch exakt `v1.14.9` |
| talosctl | `1.14.2` (devbox, nixpkgs) | Client für Logs/Health/Day-2; Skew innerhalb der Minor-Line unkritisch |
| kubectl | `1.37.1` (devbox, nixpkgs) | gleiche Minor-Line wie der Cluster (v1.37.0) – kein Skew |
| fluxcd | `2.9.6` (devbox, nixpkgs) | Flux CLI (bootstrap, reconcile) |
| kubernetes-helm | `4.3.0` (devbox, nixpkgs) | Bootstrap-Installs (Cilium vor Flux); Day-2 geht über GitOps |
| cilium chart | `1.20.6` | fix gepinnt in gitops/platform/cilium/helmrelease.yaml; SYS_MODULE-Caps gestrichen (Talos!) |

**Warum NICHT Talos v1.15.0** (→ K8s 1.38): Provider 0.13.0-beta.1 embeded erst
`v1.15.0-beta.1` – kein Beta-Provider für ein 5 Tage altes .0-Release. Regel:
0.13.0-stable abwarten, dann alle Pins zusammen heben (Runbook →
„Versionen bewusst heben").

## Fallen bei Änderungen (verifiziert, Provider-Docs 0.127.0 / 0.12.0)

**Proxmox-VM** (implementiert in `modules/talos_vm`):
- `boot_order = ["scsi0", "ide2"]`: leere Disk → SeaBIOS fällt aufs ISO zurück
  (Maintenance-Mode, :50000); nach `apply-config` bootet die VM von Disk,
  CDROM kann attached bleiben.
- q35 + CDROM: explizit `ide2` setzen – Provider-Default `ide3` ist auf q35
  ungültig.
- `agent.enabled = false` (Talos ohne qemu-guest-agent) +
  `stop_on_destroy = true` (sonst hängender ACPI-Shutdown bei Destroy).
- PVE sortiert Tags selbst → `sort()`, sonst permanenter Plan-Drift.
- Kein Cloud-Init (`initialization`) – statische IPs nur per Machine-Config-Patch.
- Kein Ballooning (`memory.floating = 0`), CPU `host`, `seabios` (legacy-ISO),
  kein `efi_disk`/TPM; `pool_id = "tofu"` zwingend (Pool-ACL).
- **Maintenance-Nodes booten vom ISO mit DHCP** – sie liegen NICHT auf den
  statischen Target-IPs! `talos_machine_configuration_apply (node=<Target-IP>)`
  erreicht sie nur, wenn dnsmasq den Node-MACs die Target-IPs als statische
  Leases gibt (`dhcp-host=MAC,10.0.10.11,cp-1` … in
  /etc/dnsmasq.d/homelab.conf). Nach Lease-Änderungen VMs einmal stop+starten
  (Lease-Lifetime 12 h, Renew erst nach 6 h).
- **eth0-Falle (2026-12-28, Tag 2 gelöst – "VIP nie announced / Worker
  :50000 zu / Worker ohne Default-Route"):** Talos-metal nutzt predictable
  interface names: die Proxmox-virtio-NIC heißt **`ens18`**, nicht `eth0`
  (dmesg: `virtio_net virtio0 ens18: renamed from eth0` – kein `net.ifnames=0`
  im Talos-Kernel). Mit `eth0` in den Config-Patches passieren drei things
  gleichzeitig unauffällig: (1) die statische IP liegt als tote AddressSpec
  `eth0/…` (layer configuration) auf einem nicht existierenden Link, während
  der **Default-dhcp4-Operator** (layer default, läuft auf jedem Link!) via
  dnsmasq-dhcp-host-Lease dieselbe IP vergibt – die Nodes scheinen
  konfiguriert, laufen aber auf DHCP; (2) der VIP-Operator
  (`OperatorSpec vip/eth0/<vip>`, `requireUp`) wartet ewig auf eth0 →
  **Layer2-VIP 10.0.10.50 wird nie announced** → Kaskade: Worker-apid kann
  CSR nicht signieren (`10.0.10.50:50001`) → Worker-`:50000` zu →
  Worker-kubelet ohne Zeit-Sync/Registrierung; (3) die RouteSpec bekommt
  `outLinkName: eth0` → **keine Default-Route** auf Workern
  ("network is unreachable" bei NTS; auf CPs rettete zeitweise der
  DHCP-Operator). Fix: `interface = "ens18"` (node_ip_patches) und
  `link = "ens18"` (vip_patch) in `envs/prod/main.tf`; Diagnosis-Beweis:
  `talosctl get operatorspecs` → `vip/eth0/10.0.10.50` vs.
  `vip/ens18/10.0.10.50`. Netzwerk-Config-Änderungen greifen live ohne
  Reboot (COSI-Controller). Achtung: `talosctl containers` zeigt ohne
  `--namespace cri` nur System-Container – die Static-Pods scheinen dann
  "verschwunden".
- **NAT-Falle (2026-12-28, Tag 1 gelöst):** `net.ipv4.ip_forward=1`
  (= `conf.all.forwarding`) propagiert NICHT an später erstellte Interfaces.
  PVE-ifup erstellt `vmbr0_WAN` nach systemd-sysctl → erbt
  `conf.default.forwarding=0` → **alle NAT-Antworten (SYN-ACK von WAN)
  sterben in `ip_error` (IpInAddrErrors)**, Outbound geht. Symptom: SYN raus
  (masq) + SYN-ACK kommt am Host an, aber Connection-Timeout im Node;
  Talos-NTS-Zeitsync ("time.cloudflare.com ... i/o timeout") ist das erste
  Opfer. Fix: `/etc/sysctl.d/99-homelab-nat.conf` setzt all/default/vmbr0_WAN
  forwarding=1. Diagnose-Werkzeuge: `kfree_skb`-Tracepoint
  (`/sys/kernel/tracing/events/skb/kfree_skb/enable`, zeigt location+reason)
  und `ip route get <dst> from <src> iif <wan-if>` (der Lookup, der fehlschlägt).
  Der "NAT-Funktionstest" `ping -I 10.0.10.1 9.9.9.9` ist host-lokal und
  testet Forwarding NICHT – er war grün, obwohl NAT defekt war.
- **Kein `startup`-Block** (Start-/Shutdown-Reihenfolge): PVE verlangt dafür
  `Sys.Modify` auf `/` (quasi root-only, per API-Test verifiziert 2026-12-28)
  – für das Token per Design unerreichbar. Optional einmalig manuell als
  root: `qm set <vmid> --startup order=1|2` (driftet nicht, Tofu verwaltet
  das Feld nicht).

**Talos-Provider** (implementiert in `envs/prod/main.tf`):
- **Installer-Image-Falle (2026-12-28, "READY False / Stage Booting" gelöst):**
  Seit Talos 1.14 wird `ghcr.io/siderolabs/installer` nicht mehr mit stable
  1.14.x beliefert (nur ≤ 1.13.x + Alphas) – der Installer liegt jetzt in der
  Image Factory: `factory.talos.dev/metal-installer/<schematic>:<version>`
  (Stock-Schematic-ID s. Versionsmatrix). Symptom eines falschen Images:
  Nodes booten das ISO, nehmen die Config an (RAM!), bleiben dann aber im
  Dashboard `STAGE Booting / READY False`; `cri: Waiting … unattended
  install`; im tofu-Apply kein Fehler (nur Timeout). Diagnose:
  `talosctl logs machined -n <IP>` → Pull-Retry-Loop mit 404. Kaskade:
  CP-VIP wird nie announced → Worker-`apid` kann CSR nicht signieren lassen
  (`dial tcp 10.0.10.50:50001: no route to host`) → Worker-`:50000` zu.
- Muster: `talos_machine_secrets` → 2 Rollen-Configs (Data-Source) →
  `talos_machine_configuration_apply` mit eigenen per-Node `config_patches`
  → `talos_cluster` (bootstraped etcd + health-gatedes `upgrade-k8s`) →
  kubeconfig/talosconfig als Outputs.
- `talos_machine` (OS-Upgrade via Tofu) bewusst NICHT genutzt (keine
  `config_patches`): Day-2-OS-Upgrades via `talosctl upgrade`.
- **v1.14-Patches NUR noch als Dokumente** – die Monolith-Config ist in
  ~30 Dokumente zerlegt; die Node-API rejektiert v1alpha1-Felder, sobald
  ein ersetzendes Dokument existiert ("already set in v1alpha1 config"):
  - `machine.install` → `UnattendedInstallConfig` (installer.image +
    provisioning.diskSelector.match [CEL, **Pflichtfeld** – der Provider
    generiert kein Default, anders als `talosctl gen config`])
  - `machine.network.hostname` → `HostnameConfig` (Feld: hostname)
  - `machine.network.nameservers` → `ResolverConfig`
    (Feld: nameservers[].address)
  - `cluster.network.cni: none` → KubeFlannelCNIConfig-Dokument der
    CP-Config per `$patch: delete` entfernen (kein CNI-Dokument = none)
  - CP-VIP → `Layer2VIPConfig` (name = VIP-IP, link = eth0)
  - `machine.network.interfaces` (statische IPs) bleiben v1alpha1 – wird
    weiterhin honoriert, kein Konflikt mit Dokumenten.
  Achtung Latenz-Falle: Schema-Fehler erscheinen teils erst im Apply gegen
  die Node-API (die Data-Source validiert laxe).
- **Maintenance-Nodes holen per DHCP Adressen** – der Provider braucht die
  Target-IPs in `node =` → dnsmasq `dhcp-host`-Leases (siehe Host-Setup
  unten), nach Lease-Änderungen VMs stop+starten.
- CP-Upgrades nie parallel (etcd-Quorum): `tofu apply -parallelism=1`.
- Rennbedingung ISO-Boot vs. :50000 → einfach zweiten Apply fahren
  (idempotent); Timeouts `create = "20m"`.

## Storage (Details: ../metal/Festplatten.md, metal-Roadmap Schritt 3)

- VM-Disks (5 Nodes, 160 GiB raw, thin) → `local-zfs` auf `sda` (solo, bis
  bestellte 2 TB als Mirror per `zpool attach` folgt).
- `zfs_arc_max` ~5 GiB deckeln; Disks per `/dev/disk/by-id` referenzieren.
- Vor `tofu apply`: `zpool create` + `pvesm add zfspool local-zfs` (Runbook →
  „Voraussetzungen").

## Offene Schritte

- [ ] **Recherche: qemu-guest-agent** als Talos-Extension
      (`siderolabs/qemu-guest-agent`, Image-Factory-Schematic statt metal-ISO)
      – lohnt sich das vs. simpler ACPI/Stop-Workflow? Dann `agent.enabled`
      + ggf. `wait_for_ip` im Modul.
- [ ] PVE-API-Token anlegen (README-Befehle, inkl. local-zfs-ACL), Env-Vars
      setzen, `tofu plan` als Connection-Check
- [ ] Host-Voraussetzungen: ZFS-Pool `local-zfs` (by-id, ARC ~5 GiB),
      Windows11-VM (600) stoppen
- [ ] `tofu plan` prüfen → `tofu apply` (ISO-Download, 5 VMs, Machine-Configs,
      etcd-Bootstrap; 10–20 Min.)
- [x] Outputs sichern (kubeconfig → `~/.kube/config`, talosconfig gitignored)
      + `talosctl health` gegen die CP-IPs *(2026-12-28: grün – inkl. Worker,
      nach eth0→ens18-Fix; Nodes NotReady bis Cilium)*
- [x] **Cilium als erstes deployen** (CNI = none!) – *done 2026-12-28:
      Bootstrap per Helm-CLI (Flux-Controller schedulen nicht auf
      NotReady-Nodes – Henne-Ei), danach Flux-Bootstrap; die HelmRelease
      adoptiert den Release. Talos-Falle gelöst: SYS_MODULE aus den
      Capability-Listen (runc: "unable to apply caps"). Nodes Ready,
      coredns läuft.* GitOps-Bootstrap (Flux auf trunk, Deploy-Key,
      Kustomization `platform`) ebenfalls done.
- [ ] Nächste Platform-Deploys: cert-manager, keycloak,
      observability, envoy-gateway (gitops/platform/)
- [x] SOPS + age eingerichtet *(2026-12-28: sops 3.13.3 + age 1.3.2 in devbox,
      age-Keypair lokal unter ~/.config/sops/age/, `.sops.yaml` Creation-Rules,
      Cluster-Secret `sops-age` in flux-system, platform-Kustomization
      decryption; E2E verifiziert – Klartext im Cluster, Chiffre nur im Git.
      Runbook + Rebuild-Anleitung: gitops/platform/README.md)*
- [ ] Danach (optional): dnsmasq-Hostnamen für `.11–.15`
      (`address=/cp-1.lab.bruell.tech/10.0.10.11` …), READMEs finalisieren

Erledigt (2026-12-28): Design-Entscheidungen · `modules/talos_vm` angelegt und
validiert · Root-Dateien nach `envs/prod` migriert (Root-`versions.tf` +
Lockfile entfernt) · `fetch-provider-docs.py` auf `envs/prod/versions.tf`
umgestellt · `.gitignore` um `*.talosconfig*`/`*.kubeconfig*` erweitert ·
`tofu init && tofu validate` grün (Lockfile committet).

## Secrets & State (Kurzfassung)

Auth per API-Token + Env-Vars, nichts ins Repo (Kingfisher-Hook prüft Commits).
Cluster-Secrets liegen im lokalen, gitignorierten Tofu-State → State-Backup
gehört in die 3-2-1-Strategie (metal-README).

**OpenBao aus der Planung entfernt (2026-12-28):** kein Bedarf an dynamischen
Credentials/PKI/Audit bei einem Admin; stattdessen **SOPS + age** für
GitOps-Secrets (Flux entschlüsselt nativ per
`kustomization.spec.decryption.provider: sops`; age-Private-Key offline
sichern). OpenBao wieder aufzunehmen, sobald kurzlebige Credentials oder
mehrere Consumer dazukommen.
