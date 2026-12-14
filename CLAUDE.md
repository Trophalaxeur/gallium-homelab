# Project instructions

## Naming conventions
- All folder names and unix paths must use kebab-case (e.g. `my-module`, not `MyModule` nor `my_module`).
- Exception: paths dictated by third-party software (e.g. `/opt/AdGuardHome/`) must not be renamed.

## Proxmox host constraints

**Never install user services directly on the Proxmox host (192.168.1.32 / gallium).**
The hypervisor must remain minimal — all services (reverse proxies, monitoring, databases, etc.)
must run in LXC containers or VMs, not on the PVE host itself.

This applies to nginx, Caddy, HAProxy, and any other application layer. If a service needs to
be reachable via a domain, provision a dedicated LXC and update the AdGuard DNS rewrite to
point to that LXC's IP.

## Ansible and the vault

Secrets are committed encrypted under two vault IDs, grouped by impact:
- `apps` — `ansible/group_vars/all/vault.yml`, service secrets deployed on the LXCs. Loaded by every playbook.
- `infra` — `secrets/` (Proxmox API token, Scaleway bucket-admin key, mTLS client CA key). Never needed by a
  playbook; read by `scripts/tf.sh`, `scripts/with-scaleway.sh` and `scripts/mtls-client-cert.sh`.

Keys come from `scripts/vault-pass-client.sh` (TPM-sealed `creds` store on thallium, no prompt);
`ansible/ansible.cfg` sets `vault_identity_list = apps@…`, resolved from the current directory, so
**run ansible commands from `ansible/`** and no vault flag is needed. Terraform runs through
`scripts/tf.sh` (injects `TF_VAR_proxmox_api_token`).

- Never print, view or decrypt vault content yourself (the user decrypts, not Claude); never read `.vault_pass`.
- Before running an ansible command, check the vault keys are available (`creds list` shows
  `ansible-vault-apps`); if not, ask the user.
- `--syntax-check` and `--check --diff` need the vault too.

## New VM / LXC checklist

Each time a new VM or LXC is added to the homelab, apply these steps before considering it done:

1. **AdGuard DNS rewrites** — add `<hostname>.lan` and `<hostname>.flefevre.fr` pointing to the VM IP in `ansible/roles/adguard-home/templates/adguard-home.yaml.j2`, then redeploy AdGuard (`ansible-playbook playbook.yml --limit adguard`).
2. **inventory.ini** — add the host to the relevant group and to `[homelab:children]`.
3. **Terraform variables** — add `<vm>_ip` and `<vm>_vmid` to `variables.tf` and `terraform.tfvars`.
4. **group_vars/all/vars.yml** — add `<vm>_ip` for use in templates.

## Next steps log
At the end of each response, if the work session produced relevant next steps, update `docs/next-steps.md`.

Each entry must follow this format:
```
## YYYY-MM-DD — <objective>

### Next steps
- ...
```

Prepend new entries at the top of the file. Never overwrite the file — always preserve existing content below the new entry. The file is gitignored and serves as a running working log.
