#!/usr/bin/env bash
# Installiert die PVE-Cluster-Root-CA user-lokal (ohne root-Rechte auf dem Client)
# und baut ein CA-Bundle aus System-CAs + PVE-CA für SSL_CERT_FILE / CURL_CA_BUNDLE.
#
# Voraussetzung: PROXMOX_VE_API_TOKEN (siehe README.md).
# Der einmalige Bootstrap über die API nutzt -k, weil die CA noch nicht vertraut ist;
# /nodes/<node>/certificates/info ist für jeden authentifizierten PVE-User lesbar
# und liefert u. a. pve-root-ca.pem (öffentliches Zertifikat, kein Secret).
set -euo pipefail

ENDPOINT="${PROXMOX_VE_ENDPOINT:-https://10.0.10.1:8006/}"
NODE="${PVE_NODE:-homelab}"
TOKEN="${PROXMOX_VE_API_TOKEN:-}"
CERT_DIR="${HOME}/.local/share/ca-certificates"
CA_FILE="${CERT_DIR}/pve-root-ca.pem"
BUNDLE_FILE="${CERT_DIR}/ca-bundle.pem"
SYSTEM_BUNDLE="${NIX_SSL_CERT_FILE:-/etc/ssl/certs/ca-certificates.crt}"

if [[ -z "$TOKEN" ]]; then
  echo "PROXMOX_VE_API_TOKEN ist nicht gesetzt – siehe README.md" >&2
  exit 1
fi
if [[ ! -f "$SYSTEM_BUNDLE" ]]; then
  echo "System-CA-Bundle nicht gefunden: $SYSTEM_BUNDLE" >&2
  exit 1
fi

endpoint="${ENDPOINT%/}"
mkdir -p "$CERT_DIR"

pem="$(curl -skf -H "Authorization: PVEAPIToken=${TOKEN}" \
  "${endpoint}/api2/json/nodes/${NODE}/certificates/info" \
  | python3 -c '
import json, sys
for entry in json.load(sys.stdin)["data"]:
    if entry.get("filename") == "pve-root-ca.pem" and entry.get("pem"):
        print(entry["pem"], end="")
        break
else:
    sys.exit("pve-root-ca.pem nicht in API-Antwort gefunden")
')"

printf '%s\n' "$pem" > "${CA_FILE}.tmp"
mv "${CA_FILE}.tmp" "$CA_FILE"
chmod 0644 "$CA_FILE"

{ cat "$SYSTEM_BUNDLE"; printf '\n'; cat "$CA_FILE"; } > "${BUNDLE_FILE}.tmp"
mv "${BUNDLE_FILE}.tmp" "$BUNDLE_FILE"
chmod 0644 "$BUNDLE_FILE"

echo "PVE-Root-CA: $CA_FILE"
echo "CA-Bundle:   $BUNDLE_FILE"
openssl x509 -in "$CA_FILE" -noout -subject -issuer -dates

# Verifikation ohne -k: TLS muss jetzt gegen das Bundle validieren.
status="$(curl -s -o /dev/null -w '%{http_code}' \
  --cacert "$BUNDLE_FILE" -H "Authorization: PVEAPIToken=${TOKEN}" \
  "${endpoint}/api2/json/version")"
echo "TLS-Check ${endpoint}/api2/json/version -> HTTP ${status}"
[[ "$status" == "200" ]]
