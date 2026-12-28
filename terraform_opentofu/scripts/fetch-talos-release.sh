#!/usr/bin/env bash
# Resolve the latest (or pinned) Talos release and print asset URLs + SHA-256.
# Usage: scripts/fetch-talos-release.sh [--version vX.Y.Z] [--arch amd64|arm64]
set -euo pipefail

REPO="siderolabs/talos"
ARCH="amd64"
VERSION=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --arch) ARCH="$2"; shift 2 ;;
    *) echo "Usage: $0 [--version vX.Y.Z] [--arch amd64|arm64]" >&2; exit 2 ;;
  esac
done

ISO="metal-${ARCH}.iso"

if [[ -n "$VERSION" ]]; then
  TAG="$VERSION"
else
  # Redirect /releases/latest -> /releases/tag/vX.Y.Z (no API rate limit)
  TAG="$(curl -fsSI -o /dev/null -w '%{redirect_url}' \
    "https://github.com/${REPO}/releases/latest" | awk -F/ '{print $NF}')"
fi

BASE="https://github.com/${REPO}/releases/download/${TAG}"
SUMS="$(curl -fsSL "${BASE}/sha256sum.txt")"
ISO_SHA="$(printf '%s\n' "$SUMS" | awk -v f="$ISO" '$2 == f {print $1}')"

if [[ -z "$ISO_SHA" ]]; then
  echo "Keine Checksumme für ${ISO} in ${BASE}/sha256sum.txt" >&2
  exit 1
fi

printf 'version:    %s\n' "$TAG"
printf 'iso:        %s/%s\n' "$BASE" "$ISO"
printf 'iso_sha256: %s\n' "$ISO_SHA"
printf 'sha256sum:  %s/sha256sum.txt\n' "$BASE"
printf 'talosctl:   %s/talosctl-linux-%s\n' "$BASE" "$ARCH"
