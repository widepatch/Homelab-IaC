---
title: Bare-Metal Host – Deep Dive (live verifiziert)
description: Ist-Zustand von homelab.lab.bruell.tech – Hardware, Netzwerk, Storage, PVE; Doku-vs-Live-Vergleich
---

# PERSONAL: Bare-Metal Host „homelab" – Deep Dive

**Datum:** 2026-12-27 · **Zugriff:** `ssh homelab` (= `homelab.lab.bruell.tech`, User `user`, liegt in der sudo-Gruppe)
**Anlass:** Verifikation des Blocks *Netzwerk & Sizing* in `TODO.md` gegen den
Live-Zustand + vollständige Hardware-Inventur.

> Diese Datei ist der persönliche Ist-Report. Alles hier wurde live per SSH
> verifiziert – die jeweils genutzten Befehle stehen bei den Abschnitten.

---

## 1. Hardware-Deep-Dive

### System

| Eigenschaft | Wert |
|---|---|
| Chassis | **Supermicro SSG-6048R-E1CR36L** (4U Storage-Server, 36× 3,5″ Hot-Swap) |
| Seriennummer | S17496626216186 |
| Mainboard | Supermicro **X10DRH-iT** (Rev 1.01), SMC X10-Familie |
| BIOS | AMI 3.4a (08/16/2021), Rev 5.11 |
| BMC/IPMI | vorhanden (ASPEED, KCS, IPMI 2.0) – `ipmitool` ist **nicht installiert** |
| OS | Debian 13 (trixie), **PVE 9.2.21**, Kernel 7.0.14-23-pve |
| Uptime | ~5,7 h (Stand 2026-12-27, ~13:11 gebootet) |

Prüfen:

```bash
ssh homelab 'pveversion; cat /sys/class/dmi/id/{sys_vendor,product_name,board_name,bios_version}'
```

### CPU

| Eigenschaft | Wert |
|---|---|
| Sockel | **2× Intel Xeon E5-2680 v4** (Broadwell-EP, LGA2011-3) |
| Kerne/Threads | 14C/28T **pro CPU** → **28 Kerne / 56 Threads** gesamt |
| Taktrate | 2,4 GHz Basis / 3,3 GHz Turbo (aktuell ~90 % Scaling) |
| Cache | L3 35 MiB je CPU (70 MiB gesamt) |
| NUMA | 2 Nodes (CPU0: 0–13,28–41 / CPU1: 14–27,42–55) |
| Virtualisierung | VT-x aktiv, **VT-d/IOMMU aktiv** (DMAR im dmesg) → PCI-Passthrough möglich |

```bash
ssh homelab 'lscpu | grep -E "Model name|Socket|Core|Thread|NUMA"; sudo dmesg | grep -m3 DMAR'
```

### RAM

| Eigenschaft | Wert |
|---|---|
| Gesamt | **48 GiB** (47 GiB sichtbar), ECC (Multi-bit, Registered) |
| Module | **6× 8 GB Samsung M393A1G40EB1-CRC**, DDR4-2400 ECC-R |
| Belegung | P1: DIMMA1/B1/C1 · P2: DIMME1/G1/H1 → **6 von 16 Slots belegt** |
| Reserve | 10 freie Slots → massives Upgrade-Potenzial (Board bis 512 GB RDIMM / 1 TB LRDIMM) |
| Swap | **keiner** (SwapTotal = 0) |

```bash
ssh homelab 'free -h; sudo dmidecode -t memory | grep -E "^\s+(Size|Locator):"'
```

> **Antwort auf die offene Frage in `TODO.md`:** Der Host hat 56 Threads und
> 48 GiB ECC-RAM – das Sizing 3 CP + 2 Worker (14 vCPU, 22 GiB) passt locker,
> sogar parallel zur Windows-VM (s. § 5).

### Netzwerk-Hardware

| Interface | Hardware | PCIe | Link | Rolle |
|---|---|---|---|---|
| `nic1_LAN` | Intel **X540-AT2** (onboard Dual-10GBase-T, `ixgbe`) | 05:00.0 | 1 Gbit/s | Trunk zum Laptop (PVID 10) |
| `nic0_WAN` | Intel **X540-AT2** (2. Port, `ixgbe`) | 05:00.1 | 1 Gbit/s | Uplink Fritzbox |
| `nic2_DMZ` | **Realtek RTL8111** (`r8169`) | 02:00.0 | **down** | undokumentiert/ungenutzt (§ 4) |
| BMC | dedizierter IPMI-Port (ASPEED) | – | – | Management (nicht konfiguriert ausgelesen) |

Beide X540-Ports laufen nur mit **1 Gbit/s** (Gegenstelle Fritzbox/Laptop);
10GBase-T wäre möglich – Stichwort für späteres NAS/Uplink-Upgrade.

### Laufwerke (6 Stück – SMART alle PASSED)

| Gerät | Modell | Größe | Typ | Std. | Getragen | Bemerkung |
|---|---|---|---|---|---|---|
| `nvme1n1` | Samsung 970 EVO Plus 250GB (S4EUNG0M145272P) | 232,9 G | NVMe | 8 961 h | 15,1 TB (3 % Wear) | `crypt1` → Root |
| `nvme0n1` | Samsung 970 EVO Plus 250GB (S4EUNM0W211763H) | 232,9 G | NVMe | 989 h | 6,7 TB (1 % Wear) | `crypt2` → Root-Mirror |
| `sda` | Seagate ST1000DM003-1ER162 (Z4YE6RSM) | 931,5 G | HDD 7200 | 2 220 h | – | ZFS-Rest `forgejo-new`, 33 °C, Realloc 0 |
| `sdc` | Hitachi HDS721010DLE630 (MSE5215V1NSLKU) | 931,5 G | HDD 7200 | 2 288 h | – | ZFS-Rest `forgejo-new`, **302 Reallocated Sectors (norm. 84) → verschlissen!** |
| `sdb` | Samsung 850 EVO 250GB (S2R6NX0J984076P) | 232,9 G | SATA-SSD | 15 521 h | – | **nur 1 GB ESP belegt**, Rest unpartitioniert |
| `sdd` | Hitachi HCS5C3232SLA380 (SCK207MM34THJC) | 298,1 G | HDD 5700 | 6 411 h | – | Altlast: EFI+ext4, ungenutzt |

Temperaturen (idle): CPUs 22–33 °C, NVMe 28–32 °C, HDDs 31–33 °C – alles kühl.
Power-Meter (Intel Node Manager via BMC): meldet „No data available" – nicht
konfiguriert. **Kein SAS-HBA verbaut** – die 36 Bays wären per C610-SATA nur
eingeschränkt nutzbar (aktuell hängen die 4 SATA-Laufwerke am Chipset-AHCI).

```bash
ssh homelab 'lsblk -o NAME,SIZE,MODEL,TRAN,ROTA,FSTYPE,MOUNTPOINT'
ssh homelab 'for d in /dev/sda /dev/sdb /dev/sdc /dev/sdd /dev/nvme0 /dev/nvme1; do sudo smartctl -a $d | grep -E "Model|Power_On|Temperature|Percentage|Reallocated|overall"; done'
```

---

## 2. Netzwerk – Ist-Zustand (live)

Topologie (stimmt mit `metal/00_install/setup/etc/network/interfaces` **1:1** überein):

```
Fritzbox ──(DHCP 192.168.178.196/24)── vmbr0_WAN ── nic0_WAN  (ixgbe, 1G)
                                              │ MASQUERADE (iptables-legacy)
Laptop ────(Trunk, untagged→VLAN10)── vmbr1_LAN (vlan-aware, vids 2-4094) ── nic1_LAN (ixgbe, 1G)
                                              │ .10 = VLAN-Subif
                                          mgmt (10.0.10.1/24) ── dnsmasq (DHCP+DNS)
```

- **`vmbr0_WAN`**: DHCP von Fritzbox → 192.168.178.196/24, Default-GW 192.168.178.1,
  DNS 192.168.178.1, IPv6 GUA/ULA aktiv
- **`vmbr1_LAN`**: VLAN-aware (VIDs 2–4094), Port `nic1_LAN` mit **PVID 10**
  (untagged Laptop-Traffic → MGMT)
- **`mgmt`**: Host-IP **10.0.10.1/24**, einziger Port `vmbr1_LAN.10`
- **dnsmasq** (nur auf `mgmt`): Domain `lab.bruell.tech`, DHCP-Pool
  **10.0.10.100–199 (12 h)**, Gateway+DNS = 10.0.10.1, `no-hosts`,
  host-records `homelab[.lab.bruell.tech] → 10.0.10.1`
- **NAT**: `-A POSTROUTING -s 10.0.10.0/24 -o vmbr0_WAN -j MASQUERADE` –
  **funktionell getestet** (ping mit Source 10.0.10.1 → 9.9.9.9 OK)
- **Filter**: Policies ACCEPT + 3 INPUT-Regeln = exakt `rules.v4`
- **PVE-WebUI**: `https://10.0.10.1:8006` aus MGMT erreichbar (API antwortet 401 ohne Ticket = korrekt)
- Aktive DHCP-Leases: `archlinux` (Laptop) = **10.0.10.161**

```bash
ssh homelab 'ip -br a; cat /etc/network/interfaces; cat /etc/dnsmasq.d/homelab.conf'
ssh homelab 'sudo iptables -t nat -S POSTROUTING; sudo bridge vlan show | grep -vE "^\s+[0-9]+\s*$"'
ssh homelab 'ping -I 10.0.10.1 -c3 9.9.9.9        # NAT-Funktionstest'
```

### VLAN-Dump (Kernauszug)

```
nic1_LAN    10 PVID Egress Untagged   (+ Altlast: VID 2)
vmbr1_LAN   1 PVID Egress Untagged, VIDs 2-4094
vmbr1_LAN.10 / mgmt / vmbr0_WAN / nic0_WAN: 1 PVID Egress Untagged
```

### Doku-vs-Live: Netzwerk ✅ (bis auf Details)

| Behauptung (`TODO.md`/Repo) | Live | Status |
|---|---|---|
| Bridge `mgmt`, VLAN 10, Host 10.0.10.1 | idem | ✅ |
| Gateway/DNS 10.0.10.1, Domain `lab.bruell.tech` | idem (dnsmasq) | ✅ |
| DHCP-Pool 10.0.10.100–199 | idem (Lease .161 aktiv) | ✅ |
| Feste Node-IPs 10.0.10.10–19 außerhalb Pool | frei, kollisionsfrei | ✅ |
| CP-VIP 10.0.10.50 | frei, ungenutzt | ✅ nutzbar |
| VM-IDs 101–105 | frei (nur 600 belegt, s. § 5) | ✅ |
| `/etc/network/interfaces` = Repo-Kopie | byte-identisch | ✅ |
| dnsmasq.conf = Repo-Kopie | funktional identisch | ⚠️ Drift: Live-Version hat überarbeitete Kommentare/Reihenfolge – Repo-Kopie in `metal/00_install/setup/` ist älter |
| „iptables-nft" (Kommentar in `rules.v4`) | **iptables v1.8.11 (legacy)**, `nft list ruleset` leer | ⚠️ Doku falsch, Regeln identisch geladen |
| – | `nic2_DMZ` (Realtek) existiert | ❌ komplett undokumentiert |
| – | VID 2 hängt als Altlast auf `nic1_LAN` | ⚠️ Runtime-Rest, nicht in Config |

---

## 3. Storage-Architektur (Ist-Zustand)

### Root-Dateisystem: LUKS + Btrfs-RAID1

```
nvme1n1p1 ─ LUKS → crypt1 (dm-0) ─┐
                                  ├─ btrfs "debian_root" RAID1 (Data+Meta)
nvme0n1p1 ─ LUKS → crypt2 (dm-1) ─┘  (54,4 GiB belegt, ~177 GiB frei)
```

- `crypt1` = Root (`/`, Subvol `@` – das **einzige** Subvolume), Passphrase beim Boot
- `crypt2` wird in der Initramfs per `decrypt_derived` (Key abgeleitet aus
  crypt1) geöffnet, `noauto` → klassisches Dual-LUKS-Btrfs-RAID1-Setup ✅
- ESP: `sdb1` (850 EVO, 1 GB) auf `/boot/efi`; Rest der 850 EVO unpartitioniert
- **Swap: keiner**

```bash
ssh homelab 'sudo btrfs filesystem show; sudo btrfs filesystem df /; cat /etc/crypttab'
```

### ZFS-Rest: Pool `forgejo-new`

Auf `sda`+`sdc` liegt ein **importierbarer ZFS-Mirror** (≈ 920 GiB nutzbar),
Zustand „last accessed by another system" – vermutlich Forgejo-Daten einer
früheren Maschine. Er ist **nicht importiert** und in keiner Doku erfasst.
⚠️ `sdc` hat 302 Reallocated Sectors → Platte vor Weiterverwendung prüfen/ersetzen.

```bash
ssh homelab 'sudo zpool import      # nur anzeigen, importiert nichts'
```

### Proxmox-Storage: ⚠️ critical finding

- **`/etc/pve/storage.cfg` existiert nicht!** PVE läuft mit dem *impliziten*
  Storage **`local`** (dir, `/var/lib/vz` auf dem Btrfs-Root, 232,8 GiB,
  23,5 % belegt).
- **`local-lvm` existiert NICHT** – die ACL `/storage/local-lvm` und die
  Annahme in `TODO.md` („local (ISO) + local-lvm (Disks)") sind damit **falsch**.
- Genutzter Platz auf `local`: VM 600 (Windows11) komplett (Disk 64 G qcow2,
  EFI-Disk, TPM-State) + ISOs (`Win11_Client_de-de.iso` ~8,4 G,
  `virtio-win.iso` ~0,8 G) → das ist der Btrfs-Verbrauch von 54 GiB.

```bash
ssh homelab 'sudo pvesm status; sudo cat /etc/pve/storage.cfg   # → No such file'
ssh homelab 'sudo qm list; sudo cat /etc/pve/qemu-server/600.conf'
```

**Konsequenz für OpenTofu:** `datastore_id = "local"` für
`proxmox_download_file` (Talos-ISO) funktioniert. Aber VM-Disks mit
`local-lvm` würden fehlschlagen. Optionen:

1. `storage.cfg` anlegen: `local` (dir) + **neuer ZFS-Storage auf importiertem
   `forgejo-new`** (beste Kapazität, ~920 GiB) – alte Daten vorher sichern!
2. oder `local` als qcow2-Dir für alles (kapazitär knapp, s. § 5)
3. oder LVM-Thin auf freiem Teil der Platten (untypisch für dies Setup)

---

## 4. PVE-Zustand & Zugriffsmodell (verifiziert)

- PVE 9.2.21, alle Kern-Dienste laufen (pveproxy, pvedaemon, pve-cluster,
  pve-firewall, zfs-zed, dnsmasq …)
- **VMs:** genau eine – **600 „Windows11"** (stopped): 8 vCPU, 16 GiB RAM,
  64 G Disk auf `local`, OVMF+TPM, Win11-ISO+virtio-win eingebunden,
  Bridge `mgmt`. Steht in **keinem** Pool (`tofu`/`brother` sind leer) und in
  keiner Doku.
- **Pools:** `tofu`, `brother` ✅ (wie README)
- **User:** `root@pam`, `terraform@pve`, `brother@pve` ✅ (wie README)
- **Token:** `terraform@pve!tofu`, `--privsep=1` ✅ (wie README)
- **Rollen:** `Terraform`, `TofuInfra`, `BrotherVM` ✅ mit exakt den
  README-Privilegien
- **ACLs:** alle 9 Einträge wie README – inkl. der *toten* ACL auf
  `/storage/local-lvm` (Objekt existiert nicht, harmless, aber irreführend)
- Kein `VM.Audit` auf `/` für Automation ✅ (Trennung intakt)

```bash
ssh homelab 'sudo pveum pool list; sudo pveum user list; sudo pveum acl list'
ssh homelab 'sudo pveum user token list terraform@pve; sudo pveum role list'
```

---

## 5. Sizing-Check gegen den TODO-Vorschlag

Vorschlag `TODO.md`: 3 CP (2 vCPU/2 GiB/20 G) + 2 Worker (4 vCPU/8 GiB/40 G).

| Ressource | Cluster-Bedarf | Host hat | Bewertung |
|---|---|---|---|
| vCPU | 3×2 + 2×4 = **14** | 56 Threads (2× E5-2680 v4) | ✅ 25 % Auslastung, viel Luft |
| RAM | 3×2 + 2×8 = **22 GiB** | 47 GiB sichtbar (48 ECC) | ✅ allein: 47 %. ⚠️ **plus laufende Windows-VM (16 GiB)** → 38 GiB + PVE-Overhead ≈ am Limit; Windows-VM vor `tofu apply` stoppen oder RAM aufrüsten (10 freie Slots!) |
| Disk | 3×20 + 2×40 = **140 G** | Btrfs-Root **~177 GiB frei** | ⚠️ Windows-VM (74 G) + ISOs bereits drauf → wird knapp; besser VM-Storage auf `forgejo-new`-ZFS (920 G) auslagern |

**Fazit:** 3 CP + 2 Worker ist machbar. Vorbedingung: Storage-Konzept klären
(`storage.cfg` + Ziel für VM-Disks). Die offene Frage „Wie viel RAM/CPU hat der
Metal-Host tatsächlich?" ist damit beantwortet.

---

## 6. Diskrepanzen & Handlungsliste

| # | Fund | Aktion |
|---|---|---|
| 1 | `storage.cfg` fehlt, `local-lvm` existiert nicht | `storage.cfg` anlegen; TODO.md-Sizing-Zeile korrigieren; tote ACL `/storage/local-lvm` entfernen oder Storage schaffen |
| 2 | ZFS-Pool `forgejo-new` (sda+sdc) unimportiert & undokumentiert | Daten prüfen/sichern, entscheiden: importieren als PVE-ZFS-Storage (→ VM-Disks) oder Platten wipe'n. **sdc hat 302 Reallocs → ersetzen?** |
| 3 | `nic2_DMZ` (Realtek, down) undokumentiert | Aufnehmen in `metal/…/etc/network/interfaces`-Doku (als reserviert/ungenutzt) oder physisch entfernen |
| 4 | iptables läuft als **legacy**, nicht nft | Kommentar in `rules.v4` korrigieren; für harte Firewall später auf nftables migrieren |
| 5 | dnsmasq.conf im Repo ist älter als Live-Version | Live-Version zurück ins Repo `metal/00_install/setup/etc/dnsmasq.d/` syncen |
| 6 | VID-2-Altlast auf `nic1_LAN` | `sudo bridge vlan del vid 2 dev nic1_LAN` (kosmetisch) |
| 7 | VM 600 „Windows11" in keinem Pool & keiner Doku | Pool zuordnen (z. B. eigener Pool `windows`) + dokumentieren; RAM-Planung beachten |
| 8 | `sdb` (850 EVO) nur 1-GB-ESP, Rest leer; `sdd` Altlast | Aufräumen: `sdd` ist Kandidat fürs Entfernen; 850-EVO-Rest z. B. als Boot-Backup/efi-Sync |
| 9 | Power-Meter (Node Manager) liefert keine Daten | BMC konfigurieren (`ipmitool` nachinstallieren) für Verbrauchs-Monitoring |
| 10 | Kein Swap | Bewusst OK für PVE; bei RAM-Knappheit lieber aufrüsten (10 freie DIMM-Slots) |

---

## 7. Verifikations-Cheatsheet (alles in einem)

```bash
# System / PVE
ssh homelab 'hostnamectl; pveversion; uptime; free -h; lscpu | grep -E "Model name|Socket|NUMA node\(s\)"'

# Hardware-Inventar
ssh homelab 'lsblk -o NAME,SIZE,MODEL,TRAN,ROTA,FSTYPE; lspci | grep -iE "ethernet|sata|nvme|vga"'
ssh homelab 'sudo dmidecode -t memory | grep -E "^\s+(Size|Locator):" ; sudo dmidecode -t system | grep -E "Product|Serial"'

# Netzwerk
ssh homelab 'ip -br a; ip r; cat /etc/network/interfaces; cat /etc/dnsmasq.d/homelab.conf; cat /var/lib/misc/dnsmasq.leases'
ssh homelab 'sudo bridge vlan show | grep -vE "^\s+[0-9]+\s*$"; sudo iptables -t nat -S POSTROUTING; sudo iptables -S'

# Storage
ssh homelab 'sudo btrfs filesystem show; sudo btrfs filesystem df /; cat /etc/crypttab; sudo zpool import'
ssh homelab 'sudo pvesm status; ls -la /etc/pve/storage.cfg 2>&1; sudo qm list'

# SMART (alle Laufwerke)
ssh homelab 'for d in /dev/sd? /dev/nvme?; do echo "== $d"; sudo smartctl -H $d | grep -E "result|health"; done'
```

> **Hinweis:** Für die Root-Befehle galt während des Deep Dives ein
> temporäres NOPASSWD (`/etc/sudoers.d/temp-opencode`), das danach wieder
> entfernt wurde. Dauerhaft empfehlenswert: gezielte sudoers-Regeln für
> read-only Inventar-Befehle statt Voll-NOPASSWD.
