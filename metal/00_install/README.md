# homelab-installer.iso

FAI-Live-ISO (Debian 13 trixie), gebaut 2026-09-19, 627 MB.
Boot-Menü: **FAI live system** (UEFI + BIOS).

## Login Live-System

| Konto | Passwort |
|---|---|
| `installer` | `run` |
| `root` | gesperrt |

sshd ist aktiv (sobald DHCP lief).

## Ablauf (Live-System)

```bash
bash /usr/local/bin/autoscript.sh      # klont Repo -> ~/homelab-install-setup
lsblk -o NAME,SIZE,MODEL,TRAN          # DISK1 / DISK2 / BOOTDEV ermitteln
cp ~/homelab-install-setup/.env.example ~/homelab-install-setup/.env
nano ~/homelab-install-setup/.env      # DISK1, DISK2, BOOTDEV, Passwörter, SSH_PUBKEY
sudo bash ~/homelab-install-setup/setup.sh   # !!! löscht alle drei Disks
sudo reboot                            # BOOTDEV -> rEFInd -> Debian 13
```
