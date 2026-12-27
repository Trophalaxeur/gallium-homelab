#!/usr/bin/env bash
# Terraform wrapper for terraform/platform/ (cluster firewall, VM images): injects the Proxmox
# platform token from the infra vault as TF_VAR_proxmox_platform_api_token (environment only,
# never written to disk). Same contract as scripts/tf.sh.
#   scripts/tf-platform.sh plan | apply | …
set -euo pipefail

scripts_dir=$(cd "$(dirname "$0")" && pwd)

TF_VAR_proxmox_platform_api_token=$("$scripts_dir/infra-vault.sh" get proxmox_platform_api_token)
export TF_VAR_proxmox_platform_api_token

exec terraform -chdir="$scripts_dir/../terraform/platform" "$@"
