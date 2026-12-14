#!/usr/bin/env bash
# Ansible vault password client (the `-client` suffix makes Ansible pass `--vault-id <label>`).
# Prints the key of the requested vault ID from the TPM-sealed local store: `creds get
# ansible-vault-<label>` (Dotfiles `bin/creds`, systemd-creds). No prompt, nothing on disk.
#
# Vault IDs, grouped by impact:
#   apps  — ansible/group_vars/all/vault.yml: service secrets deployed on the LXCs
#   infra — secrets/*.vault*: Proxmox API token, Scaleway admin key, mTLS client CA key;
#           never leaves thallium, never needed by a playbook
#
# On a new machine: `creds set ansible-vault-apps` / `ansible-vault-infra` (keys in LastPass).
set -euo pipefail

label=
while [[ $# -gt 0 ]]; do
  case $1 in
    --vault-id) label=${2:-}; shift 2 ;;
    *) shift ;;
  esac
done

case $label in
  apps | infra) exec creds get "ansible-vault-$label" ;;
  *) echo "vault-pass-client: unknown vault id '$label' (expected apps or infra)" >&2; exit 1 ;;
esac
