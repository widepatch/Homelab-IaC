#!/usr/bin/env bash
# Legt das gepinnte Talos-metal-ISO idempotent auf dem PVE-ISO-Storage ab.
#
# Host-Prerequisite wie ZFS-Pool/ACLs – BEWUSST außerhalb von OpenTofu:
#   - als Resource würde `tofu destroy` das ISO löschen (365 MB Re-Download
#     bei jedem Neuanfang)
#   - Wiederverwendung einer existierenden Datei als Resource ist mit dem
#     bpg-Provider nicht abbildbar (overwrite_unmanaged=false => Error,
#     true => löscht + lädt neu)
#
# Version + SHA256: single source of truth = envs/prod/variables.tf
# (talos_version / talos_iso_checksum) – das Skript liest sie von dort.
#
# Cache-Verhalten: Existiert die Datei bereits MIT korrektem SHA, passiert
# nichts (Exit 0). Existiert sie nicht oder SHA weicht ab: Download direkt
# auf dem Host (.part + mv), danach SHA-Verifikation (bei Misserfolg wird
# die Datei wieder entfernt, Exit 1).
#
# Usage:  scripts/push-talos-iso.sh [--ssh-host homelab]
set -euo pipefail

SSH_HOST="homelab"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --ssh-host) SSH_HOST="$2"; shift 2 ;;
    *) echo "Usage: $0 [--ssh-host homelab]" >&2; exit 2 ;;
  esac
done

ISO_DIR="/var/lib/vz/template/iso"   # Storage 'local' (dir auf sdb)
VARS="$(cd "$(dirname "$0")/.." && pwd)/envs/prod/variables.tf"

VERSION="$(grep -A6 'variable "talos_version"' "$VARS" | grep -oP 'default\s*=\s*"\K[^"]+')"
SHA="$(grep -A6 'variable "talos_iso_checksum"' "$VARS" | grep -oP 'default\s*=\s*"\K[^"]+')"
FILE="talos-${VERSION}-metal-amd64.iso"
URL="https://github.com/siderolabs/talos/releases/download/${VERSION}/metal-amd64.iso"

if [[ -z "$VERSION" || -z "$SHA" ]]; then
  echo "Konnte Version/SHA nicht aus $VARS lesen (talos_version/talos_iso_checksum)." >&2
  exit 1
fi

echo "Version:  $VERSION"
echo "Datei:    $FILE"
echo "SHA-256:  $SHA"

remote_sha() {
  ssh -o BatchMode=yes "$SSH_HOST" "sha256sum '$ISO_DIR/$FILE' 2>/dev/null | cut -d' ' -f1" 2>/dev/null || true
}

# 1) Cache-Check: Datei da + SHA korrekt -> fertig
CURRENT="$(remote_sha)"
if [[ "$CURRENT" == "$SHA" ]]; then
  echo "OK: ISO bereits auf ${SSH_HOST}:${ISO_DIR}/ vorhanden, SHA verifiziert – nichts zu tun."
  exit 0
fi
if [[ -n "$CURRENT" ]]; then
  echo "ISO vorhanden, aber SHA weicht ab – ersetze (beschädigt/veraltet)."
  ssh -o BatchMode=yes "$SSH_HOST" "sudo -n rm -f '$ISO_DIR/$FILE' '$ISO_DIR/$FILE.part'"
fi

# 2) Download direkt auf dem Host (atomar per .part + mv)
echo "Lade $URL auf $SSH_HOST ..."
ssh -o BatchMode=yes "$SSH_HOST" \
  "sudo -n curl -fL --retry 3 -o '$ISO_DIR/$FILE.part' '$URL' && sudo -n mv '$ISO_DIR/$FILE.part' '$ISO_DIR/$FILE'"

# 3) Verifikation – bei Misserfolg Datei entfernen
CURRENT="$(remote_sha)"
if [[ "$CURRENT" != "$SHA" ]]; then
  echo "FEHLER: SHA nach Download falsch (ist: $CURRENT) – Datei entfernt, bitte erneut versuchen." >&2
  ssh -o BatchMode=yes "$SSH_HOST" "sudo -n rm -f '$ISO_DIR/$FILE'"
  exit 1
fi
echo "OK: $FILE liegt auf ${SSH_HOST}:${ISO_DIR} und ist verifiziert."
