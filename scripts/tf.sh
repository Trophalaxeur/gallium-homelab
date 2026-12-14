#!/usr/bin/env bash
# Terraform wrapper: injects the Proxmox API token from the infra vault as TF_VAR_proxmox_api_token
# (environment only, never written to disk) and runs terraform in terraform/.
#   scripts/tf.sh plan | apply | …
set -euo pipefail

scripts_dir=$(cd "$(dirname "$0")" && pwd)

TF_VAR_proxmox_api_token=$("$scripts_dir/infra-vault.sh" get proxmox_api_token)
export TF_VAR_proxmox_api_token

exec terraform -chdir="$scripts_dir/../terraform" "$@"
