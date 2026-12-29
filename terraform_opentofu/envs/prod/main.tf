###############################################################################
# Talos-Cluster "prod" – Infra (Proxmox) + Bootstrap (siderolabs/talos) in einem
# Root-Modul. Ablauf bei erstem apply:
#
#   1. ISO als Host-Prerequisite         → scripts/push-talos-iso.sh (Cache,
#                                          kein Re-Download bei Destroy/Apply)
#   2. 5 VMs (module talos_vm, for_each)  → booten vom ISO in den Maintenance-Mode
#   3. talos_machine_secrets              → Cluster-PKI
#   4. Rollen-Configs + per-Node-Patches  → statische IPs, Hostname, VIP, Install-Disk
#   5. talos_machine_configuration_apply  → installiert Talos auf die VM-Disks
#   6. talos_cluster                      → bootstraped etcd, wartet auf CP-Health
#   7. kubeconfig/talosconfig             → Outputs (sensitive)
#
# CNI ist bewusst "none" – Cilium wird als ERSTES via GitOps deployt
# (gitops/platform/cilium). Bis dahin sind die Nodes NotReady.
###############################################################################

###############################################################################
# 1. Talos-metal-ISO – Host-Prerequisite, NICHT Teil des Apply!
#
# Bewusst außerhalb von OpenTofu (scripts/push-talos-iso.sh, idempotent +
# SHA-verifiziert): als Resource würde `tofu destroy` das ISO löschen und
# jeder Neuanfang 365 MB nachladen. Provider-Semantik macht Wiederverwendung
# als Resource unmöglich (overwrite_unmanaged=false error, true lädt neu).
# Version + SHA: single source of truth in variables.tf (Skript liest sie).
###############################################################################

locals {
  # File-ID des ISO auf dem Storage `local` – MUSS vorher per Skript liegen
  iso_file_id = "${var.iso_datastore_id}:iso/talos-${var.talos_version}-metal-amd64.iso"
}

###############################################################################
# 2. VMs – alle Einstellungen talos-spezifisch gekapselt in modules/talos_vm
###############################################################################

module "talos_vm" {
  source   = "../../modules/talos_vm"
  for_each = var.nodes

  name         = each.key
  vm_id        = each.value.vm_id
  role         = each.value.role
  node_name    = var.proxmox_node_name
  pool_id      = var.proxmox_pool_id
  cores        = each.value.cores
  memory_mb    = each.value.memory
  disk_gb      = each.value.disk
  datastore_id = var.vm_datastore_id
  bridge       = var.vm_bridge
  mac_address  = each.value.mac # gepinnt -> dnsmasq-Lease/Target-IP bleibt stabil
  iso_file_id  = local.iso_file_id # Host-Prerequisite (scripts/push-talos-iso.sh)

  tags = [each.value.role]
}

###############################################################################
# 3. Cluster-Secrets – einmalig generiert, bleiben im (lokalen) Tofu-State
###############################################################################

resource "talos_machine_secrets" "this" {
  # Contract MUSS zur Talos-Minor-Line des Provider-SDKs passen (0.12.0 -> v1.14)
  talos_version = var.talos_config_contract
}

###############################################################################
# 4. Machine-Configs – generisch pro Rolle, gemeinsame Patches
###############################################################################

locals {
  controlplane_ips = [for name, n in var.nodes : n.ip if n.role == "controlplane"]
  worker_ips       = [for name, n in var.nodes : n.ip if n.role == "worker"]
  all_ips          = [for n in values(var.nodes) : n.ip]

  # Reihenfolge deterministisch (Map-Iteration = lexikalisch nach Key): cp-1 zuerst
  bootstrap_node = local.controlplane_ips[0]

  ###############################################################################
  # Talos v1.14: die Monolith-Config ist in eigenstaendige Dokumente zerlegt.
  # Die Node-API REJEKTIERT alte v1alpha1-Felder, sobald es ein ersetzendes
  # Dokument gibt (Fehler: "X is already set in v1alpha1 config" /
  # "incompatible with v1alpha1 config"). Alle Patches unten deshalb als
  # Dokumente, nicht mehr als v1alpha1-Volltext-Patch.
  ###############################################################################

  # ISO-Install: UnattendedInstallConfig ersetzt machine.install. Der Provider
  # erzeugt das Dokument NICHT selbst (im Gegensatz zu `talosctl gen config`)
  # und ohne installer.image wuerde ein Image-Factory-Boot-Agent erwartet –
  # unser ISO kommt aber von den GitHub-Releases -> image explizit.
  #
  # WICHTIG (2026-12-28, "Booting/READY False"-Haenger geloest): Seit Talos
  # 1.14 werden die Installer-Images NICHT mehr auf ghcr.io/siderolabs/installer
  # gepublished (dort gibt es nur <= 1.13.x stable + 1.14-alphas; Pull-Loop mit
  # 404, kein Fehler im tofu-Output!). Korrekt ist die Image Factory:
  #   factory.talos.dev/metal-installer/<schematic>:<version>
  # <schematic> = Stock-Schematic-ID (GitHub-ISO ohne Extensions),
  # versionsunabhaengig – siehe variables.tf + TODO.md Versionsmatrix.
  install_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "UnattendedInstallConfig"
    installer = {
      image = "factory.talos.dev/metal-installer/${var.talos_installer_schematic}:${var.talos_version}"
    }
    provisioning = {
      diskSelector = {
        # VM hat genau eine virtio-scsi-Disk (scsi0 auf local-zfs).
        # CEL-Ausdruck gegen das Disk-Inventory des Nodes.
        match = "disk.dev_path == \"${var.install_disk}\""
      }
      wipe = true
    }
  })

  # DNS: ResolverConfig ersetzt machine.network.nameservers
  resolver_patch = yamlencode({
    apiVersion  = "v1alpha1"
    kind        = "ResolverConfig"
    nameservers = [for ip in var.nameservers : { address = ip }]
  })

  # CNI "none": CP-Config enthaelt ein KubeFlannelCNIConfig-Dokument (Default
  # CNI Flannel) -> ganz loeschen; ohne CNI-Dokument installiert Talos kein
  # CNI. Cilium kommt als ERSTES via GitOps (gitops/platform/cilium).
  flannel_delete_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeFlannelCNIConfig"
    "$patch"   = "delete"
  })

  # CP-VIP: Layer2VIPConfig-Dokument (seit 1.12; das v1alpha1-Feld
  # machine.network.interfaces[].vip ist im v1.14-Contract entfernt)
  #
  # WICHTIG (2026-12-28, "Worker-apid :50000 zu / VIP nie announced" geloest):
  # link MUSS das echte Interface sein. Talos-metal renamt die Proxmox-virtio-NIC
  # per Kernel-udev NICHT auf eth0, sondern auf ens18 (dmesg: "virtio_net virtio0
  # ens18: renamed from eth0" - kein net.ifnames=0 im Talos-Kernel). Der
  # VIP-Operator (OperatorSpec vip/<link>/<vip>, requireUp) wartet sonst fuer
  # immer auf ein nicht existierendes Interface -> Layer2-VIP wird nie announced.
  vip_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "Layer2VIPConfig"
    name       = var.cluster_vip
    link       = "ens18"
  })

  # Hostname: das Provider-Default-Dokument ist "auto: stable" – mit unserem
  # statischen hostname gemergt wirft die Validierung "'auto' and 'hostname'
  # cannot be set at the same time". Default-Dokument loeschen, das eigene
  # kommt per Node im Apply (node_hostname_patches).
  hostname_delete_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "HostnameConfig"
    "$patch"   = "delete"
  })

  ###############################################################################
  # etcd-Advertise-Subnet pinnen (2026-12-29, "Cluster tot nach Proxmox-Reboot"):
  # Cilium (Default-Pod-CIDR 10.0.0.0/8!) legt auf jedem Node cilium_host mit
  # einer Pod-IP an. Talos waehlt als etcd-Advertise-Adresse default die "first
  # routable address" des Nodes – das war die Pod-IP: Talos hat die etcd-Member-
  # Peer-URLs per Member-Update auf 10.0.2.214/10.0.3.210/10.0.4.221 umgestellt.
  # Warm lief das ueber das Cilium-Overlay, KALT (alle Nodes gleichzeitig nach
  # Host-Reboot) entsteht ein Deadlock: etcd-Quorum braucht das Overlay, das
  # Overlay (Cilium) braucht den Apiserver, der Apiserver braucht das Quorum.
  # advertisedSubnets zwingt Talos, die Peer-URL aus dem MGMT-Netz zu waehlen
  # (listenSubnets defaultet dann ebenfalls auf advertisedSubnets).
  # Achtung: etcd liest diese Settings erst beim (Neu)Start – Aenderungen
  # erfordern etcd-Restart/Node-Reboot.
  ###############################################################################
  etcd_subnet_patch = yamlencode({
    cluster = {
      etcd = {
        advertisedSubnets = [var.mgmt_subnet]
      }
    }
  })

  ###############################################################################
  # Talos-API-Zugang fuer Pods (2026-12-29, Backup-Setup): Der talos-backup-
  # CronJob (gitops/platform/talos-backup) zieht etcd-Snapshots UEBER die
  # Talos-API (Rolle os:etcd:backup) und pusht sie age-verschluesselt nach S3.
  # Dafuer muss der Apiserver-Proxy auf den ControlPlane-Nodes den Zugriff aus
  # genau dem Namespace "talos-backup" mit genau dieser Rolle erlauben
  # (Default: kubernetesTalosAPIAccess DEAKTIVIERT -> ohne Patch 403 auf der
  # Talos-API). machine.features bleibt im v1.14-Contract v1alpha1-patchbar
  # (kein ersetzendes Dokument). Rollout per tofu apply – wird ohne Reboot
  # uebernommen; falls der Filter wider Erwarten traege ist: Node-Reboot.
  ###############################################################################
  talos_api_access_patch = yamlencode({
    machine = {
      features = {
        kubernetesTalosAPIAccess = {
          enabled                     = true
          allowedRoles               = ["os:etcd:backup"]
          allowedKubernetesNamespaces = ["talos-backup"]
        }
      }
    }
  })

  # kubelet-Node-IP pinnen (gleiche Wurzel wie etcd_subnet_patch): Die CP-Nodes
  # hatten die Cilium-Pod-IPs als InternalIP registriert (kubectl get nodes).
  # KubeNodeConfig (Dokument seit v1.14; das Provider-Default-Dokument ist leer)
  # -> validSubnets begrenzt die kubelet-Node-IP-Auswahl auf das MGMT-Netz.
  # Auch kubelet liest nodeIP erst beim (Neu)Start – Talos startet kubelet bei
  # Config-Aenderung automatisch neu.
  kubelet_node_ip_patch = yamlencode({
    apiVersion = "v1alpha1"
    kind       = "KubeNodeConfig"
    nodeIP = {
      validSubnets = [var.mgmt_subnet]
    }
  })

  common_patches = [
    local.install_patch,
    local.resolver_patch,
    local.hostname_delete_patch,
    local.kubelet_node_ip_patch,
  ]

  controlplane_patches = [
    local.flannel_delete_patch,
    local.vip_patch,
    local.etcd_subnet_patch,
    local.talos_api_access_patch,
  ]

  # Node-spezifisch: statische IP bleibt v1alpha1 (interfaces/routes werden
  # weiterhin honoriert – kein ersetzendes Dokument in der Provider-Config),
  # der Hostname dagegen als HostnameConfig-Dokument.
  #
  # interface = "ens18" (NICHT eth0!): Talos-metal nutzt predictable naming,
  # die Proxmox-virtio-NIC heisst ens18. Mit "eth0" liegt die Config-IP als
  # tote AddressSpec auf einem nicht existierenden Link (layer configuration),
  # waehrend der Default-dhcp4-Operator auf ens18 weiterlaeuft – die Nodes
  # liefen nur wegen der dnsmasq-dhcp-host-Static-Leases.
  node_ip_patches = {
    for name, n in var.nodes :
    name => yamlencode({
      machine = {
        network = {
          interfaces = [
            {
              interface = "ens18"
              dhcp      = false
              addresses = ["${n.ip}/${var.node_cidr_prefix}"]
              routes = [
                {
                  network = "0.0.0.0/0"
                  gateway = var.gateway
                }
              ]
            }
          ]
        }
      }
    })
  }

  node_hostname_patches = {
    for name, n in var.nodes :
    name => yamlencode({
      # Neues HostnameConfig-Dokument (das Default-Dokument mit auto:stable
      # wurde bereits in den common_patches der Data-Source geloescht)
      apiVersion = "v1alpha1"
      kind       = "HostnameConfig"
      hostname   = name
    })
  }
}

data "talos_machine_configuration" "controlplane" {
  cluster_name       = var.cluster_name
  cluster_endpoint   = var.cluster_endpoint
  machine_type       = "controlplane"
  machine_secrets    = talos_machine_secrets.this.machine_secrets
  kubernetes_version = var.kubernetes_version
  talos_version      = var.talos_config_contract

  config_patches = concat(local.common_patches, local.controlplane_patches)
}

data "talos_machine_configuration" "worker" {
  cluster_name       = var.cluster_name
  cluster_endpoint   = var.cluster_endpoint
  machine_type       = "worker"
  machine_secrets    = talos_machine_secrets.this.machine_secrets
  kubernetes_version = var.kubernetes_version
  talos_version      = var.talos_config_contract

  config_patches = local.common_patches
}

###############################################################################
# 5. Config-Apply – installiert Talos auf die VM-Disks (Maintenance -> Install
#    -> Reboot -> bootet von Disk). Per-Node-Patches direkt hier (Schema kennt
#    config_patches auf der Apply-Ressource).
###############################################################################

resource "talos_machine_configuration_apply" "node" {
  for_each = var.nodes

  node                 = each.value.ip

  client_configuration        = talos_machine_secrets.this.client_configuration
  machine_configuration_input = each.value.role == "controlplane" ? data.talos_machine_configuration.controlplane.machine_configuration : data.talos_machine_configuration.worker.machine_configuration
  config_patches = [
    local.node_ip_patches[each.key],
    local.node_hostname_patches[each.key],
  ]

  depends_on = [
    module.talos_vm,
  ]

  timeouts = {
    create = "20m" # ISO-Boot ~1 Min.; Puffer für langsame Starts
    update = "20m"
  }
}

###############################################################################
# 6. Bootstrap – etcd auf der ersten CP initialisieren + K8s-Version verwalten
#    (kubernetes_version-Bump = health-gatedes upgrade-k8s). Ressource wird erst
#    healthy/completes, wenn der Talos-Layer (etcd, apid, kubelet) auf ALLEN
#    Control-Plane-Nodes steht.
###############################################################################

resource "talos_cluster" "this" {
  node                 = local.bootstrap_node
  control_plane_nodes  = local.controlplane_ips
  client_configuration = talos_machine_secrets.this.client_configuration
  kubernetes_version   = var.kubernetes_version

  depends_on = [talos_machine_configuration_apply.node]

  timeouts = {
    create = "30m"
    update = "30m"
  }
}

###############################################################################
# 7. Client-Zugänge – kubeconfig + talosconfig als sensitive Outputs
###############################################################################

resource "talos_cluster_kubeconfig" "this" {
  # Resource statt (deprecated) Data-Source – Provider 0.12.0
  depends_on           = [talos_cluster.this]
  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.bootstrap_node
}

data "talos_client_configuration" "this" {
  cluster_name         = var.cluster_name
  client_configuration = talos_machine_secrets.this.client_configuration
  nodes                = local.all_ips
  endpoints            = local.controlplane_ips
}
