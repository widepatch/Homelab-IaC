#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="${1:-.}"

DIRS=(
  "metal/installer"
  "metal/ansible"
  "tofu/modules"
  "tofu/envs/dev"
  "tofu/envs/prod"
  "tofu/envs/demo"
  "talos/base"
  "talos/envs/dev"
  "talos/envs/prod"
  "talos/envs/demo"
  "gitops/clusters/dev"
  "gitops/clusters/prod"
  "gitops/clusters/demo"
  "gitops/platform/cilium"
  "gitops/platform/cert-manager"
  "gitops/platform/envoy-gateway"
  "gitops/platform/keycloak"
  "gitops/platform/oauth2-proxy"
  "gitops/platform/openbao"
  "gitops/platform/observability"
  "gitops/apps/base"
  "gitops/apps/overlays/dev"
  "gitops/apps/overlays/prod"
  "gitops/apps/overlays/demo"
)

# Zusaetzlich Top-Level-Ordner mit README versorgen
README_DIRS=(
  "metal"
  "tofu"
  "tofu/envs"
  "talos"
  "talos/envs"
  "gitops"
  "gitops/clusters"
  "gitops/platform"
  "gitops/apps"
  "gitops/apps/overlays"
  "${DIRS[@]}"
)

human_title() {
  local path="$1"
  local last="${path##*/}"
  case "$last" in
    dev)   echo "Dev Environment" ;;
    prod)  echo "Prod Environment" ;;
    demo)  echo "Demo Environment" ;;
    tofu)  echo "OpenTofu" ;;
    metal) echo "Metal Host" ;;
    talos) echo "Talos Linux" ;;
    *)     echo "$last" | tr '_-' ' ' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) substr($i,2)}1' ;;
  esac
}

for dir in "${DIRS[@]}"; do
  target="$ROOT_DIR/$dir"
  if [[ ! -d "$target" ]]; then
    mkdir -p "$target"
    echo "created: $target"
  fi
done

for dir in "${README_DIRS[@]}"; do
  readme="$ROOT_DIR/$dir/README.md"
  if [[ ! -e "$readme" ]]; then
    title="$(human_title "$dir")"
    cat > "$readme" <<EOF
---
title: ${title}
description: Documentation for ${dir}
---

# ${title}

<!-- TODO: Describe scope, conventions, and operational notes for ${dir}. -->
EOF
    echo "wrote:   $readme"
  fi
done
