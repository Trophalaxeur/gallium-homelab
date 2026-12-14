---
title: "Secrets Inventory & Recovery Guide"
description: "Complete inventory of all secrets and credentials, with step-by-step recovery procedures."
---

# Secrets Inventory & Recovery Guide

This document lists every secret used in this project, where it lives, and how to recover it if lost.

> Every homelab secret is committed **encrypted** with Ansible vault, under two vault IDs grouped by impact:
> `apps` (`ansible/group_vars/all/vault.yml`, service secrets deployed on the LXCs) and `infra`
> (`secrets/`, admin credentials that never leave thallium). The two vault keys are the only secrets
> outside git: LastPass `ansible-vault-apps` / `ansible-vault-infra` (reference copies) and the
> TPM-sealed store on thallium (`creds`, read by `scripts/vault-pass-client.sh`, no prompt).

> **For disaster recovery** (lost Thallium / full rebuild — Scénario 7), follow the
> ordered [secret-recreation checklist in backup.md](backup.md#secret-recreation-checklist-scénario-7--the-critical-artifact).
> This page is the canonical *inventory*; backup.md frames the same secrets as a
> rebuild runbook.

---

## Secrets inventory

| Secret | Location | Committed |
|---|---|---|
| `proxmox_api_token` | `secrets/infra.vault.yml` (vault `infra`, injected by `scripts/tf.sh`) | Yes, encrypted |
| LXC root password | None: locked on every LXC except pbs (console = root shell, `cmode: shell`) | — |
| pbs root password (PBS web UI `root@pam`) | LastPass `pbs-root-password` | No |
| Proxmox `root@pam` password (gallium) | LastPass | No |
| AdGuard admin password (plaintext) | Password manager only | No |
| AdGuard admin password hash (bcrypt) | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `online_api_key` (acme.sh DNS-01) | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `vault_smtp_password` (Gmail App Password) | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `vault_claude_oauth_token` | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `vault_gh_admin_token` (PAT, deploy key registration only) | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `vault_multica_pat` (Multica cloud API token — Phase 2) | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `vault_immich_db_password` | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `vault_rclone_scaleway_access_key` / `vault_rclone_scaleway_secret_key` (scoped IAM key) | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| `vault_kuma_push_rclone_scaleway` / `vault_kuma_push_rclone_hdd` / `vault_kuma_push_object_lock_renew` (deadman tokens) | `ansible/group_vars/all/vault.yml` (vault `apps`) | Yes, encrypted |
| Immich SMTP app password | Immich DB (set in the UI, not IaC) | No |
| Scaleway bucket-admin key | `secrets/infra.vault.yml` → `scaleway_admin_env` (used through `scripts/with-scaleway.sh`) | Yes, encrypted |
| Vault keys `apps` / `infra` | LastPass + TPM-sealed `creds` on thallium | No |
| palladium client CA key (signs device certificates, mTLS) | `secrets/client-ca.key.vault` (vault `infra`, the key itself passphrase-protected; passphrase in LastPass `gallium-mtls-client-ca`) | Yes, encrypted |

---

## Recovery procedures

### `proxmox_api_token` lost

Regenerate the token in the Proxmox UI:

1. Datacenter → Permissions → API Tokens
2. Select `terraform@pve!terraform_token` → Remove
3. Re-create: `pveum user token add terraform@pve terraform_token --privsep=0`
4. Copy the new UUID secret → `ansible-vault edit --vault-id infra@scripts/vault-pass-client.sh secrets/infra.vault.yml` (`proxmox_api_token`)

### LXC root access without a password

LXC root passwords are locked (`passwd -l root`) except on pbs, whose PBS web UI logs in as
`root@pam`. Terraform no longer sets one (`initialization.user_account` is in `ignore_changes`).
Rescue path: Proxmox UI → LXC → **Console** opens a root shell directly (`cmode: shell`; only
`root@pam` holds `VM.Console`), or gallium → Shell → `pct enter <vmid>`.

pbs root password lost: `pct enter 103` → `passwd root`, then update LastPass `pbs-root-password`.

### AdGuard admin password / vault lost

If `vault.yml` or the ansible-vault password is lost, re-generate everything:

```bash
# 1. Generate a new bcrypt hash
python3 -c "import bcrypt; print(bcrypt.hashpw(b'YOUR_PASSWORD', bcrypt.gensalt(10)).decode())"

# 2. Edit the vault in place: plaintext only lives in the editor's temp file, never in the
#    working tree (vault.yml is tracked). From ansible/, the apps vault ID comes from ansible.cfg.
cd ansible && ansible-vault edit group_vars/all/vault.yml   # adguard_admin_password_hash: "$2a$10$..."
```

If the vault key itself is lost, recreate the file encrypted from the start (never write it in
clear): `ansible-vault create --encrypt-vault-id apps group_vars/all/vault.yml`.

Then re-run the playbook to apply the new password:

```bash
cd ansible && ansible-playbook playbook.yml   # vault key from ansible.cfg (vault_identity_list)
```

### `online_api_key` lost

Generate a new API key in the Online.net console (Account → API keys) and update `vault.yml` via `ansible-vault edit`. acme.sh will pick it up on the next renewal cron run.

### adguard→`<host>` cert deploy key lost / rotate

Not a vault secret. The ed25519 keys acme.sh (on adguard) uses to push each TLS cert over SSH are generated on adguard at deploy time (`playbook.yml` adguard play) and live only at `/root/.ssh/<host>-cert-deploy` there — one pair per target (`immich`, `uptime`, `hassium`, `palladium`). To rotate:

1. On **adguard**: `rm /root/.ssh/<host>-cert-deploy{,.pub}`.
2. `ansible-playbook playbook.yml --limit adguard,<host>` — adguard regenerates the pair, the target re-authorizes the new public half for `certdeploy` (`exclusive: true` drops the old one).

### palladium client CA key lost / leaked

The CA signs the device certificates palladium accepts (docs/palladium.md).

- **Lost** (vault file or passphrase gone): existing devices keep
  working, but no new one can be issued. Create a new CA and re-issue every
  device: delete `secrets/client-ca.key.vault`, `ansible/roles/palladium/files/client-ca.pem` and
  `files/client-certs/*.pem`, run `./scripts/mtls-client-cert.sh ca`, then
  `issue <device>` for each, commit, `--limit palladium`, reinstall each `.p12`.
- **Leaked**: low impact on its own — palladium also requires each device's
  certificate to be listed in `files/client-certs/`, so a certificate forged
  with the stolen key is refused. Rotate anyway, with the same procedure.

### Neon vault secrets lost

| Secret | How to regenerate |
|---|---|
| `vault_smtp_password` | Generate a new Gmail App Password (`me@flefevre.fr` → Google Account → Security → 2-Step Verification → App passwords). |
| `vault_claude_oauth_token` | Run `claude setup-token` on your local machine where Claude Code is logged in. |
| `vault_gh_admin_token` | GitHub → Settings → Developer settings → PAT (classic) → scope `repo`. Used once for deploy key registration; can be deleted after Phase 1. |
| `vault_multica_pat` | Generate a new API token on multica.ai (Settings → API tokens). Update vault, then `ansible-playbook --tags phase2`. |

### Immich / backup secrets lost

These are all re-issuable from their source — see the
[backup.md recreation checklist](backup.md#secret-recreation-checklist-scénario-7--the-critical-artifact)
for the full list and where to regenerate each. Highlights:

| Secret | How to regenerate |
|---|---|
| `vault_immich_db_password` | New value **before first Immich start**; on restore it must match the dump's role password. |
| `vault_rclone_scaleway_access_key` / `vault_rclone_scaleway_secret_key` | Scaleway → IAM → regenerate a **scoped** key on `homelab-photos-backup` (kept in LastPass "Scaleway Gallium backup API key"). Distinct provider account from `online_api_key`. |
| `vault_kuma_push_rclone_scaleway` / `vault_kuma_push_rclone_hdd` / `vault_kuma_push_object_lock_renew` | Recreate the three Push monitors in the Uptime Kuma UI, copy each token back into the vault. |
| Immich SMTP app password | New Gmail App Password, re-entered in the Immich UI (stored in the Immich DB, not the vault). |

### SSH key lost

thallium's admin key is TPM-bound (`ssh-tpm-agent`, ECDSA P-256): the private half cannot be
copied, so a lost or reinstalled machine means a new key, never a restore. Public half:
`~/.ssh/id_ecdsa.pub`. On the new machine:

```bash
sudo pacman -S ssh-tpm-agent && sudo usermod -aG tss "$USER"   # then log in again
systemctl --user enable --now ssh-tpm-agent.socket
ssh-tpm-keygen -C "$USER@$(hostname)-tpm"                       # → ~/.ssh/id_ecdsa.tpm + .pub
```

Then authorize the new public key (from a machine or console that still has access, e.g.
gallium → Shell, then `pct enter <vmid>` for each LXC):
- `ansible/group_vars/all/vars.yml` and `terraform/terraform.tfvars` (`ssh_public_key`): neonuser via
  Ansible, new LXCs via Terraform (`user_account` is in `ignore_changes`).
- root on gallium and on every existing LXC: append it to `/root/.ssh/authorized_keys`.
- GitHub: `gh ssh-key add ~/.ssh/id_ecdsa.pub`.

---

## LastPass recommended structure

```
Homelab / ansible-vault-infra       ← key of the infra vault (secrets/)
Homelab / ansible-vault-apps        ← key of the apps vault (group_vars/all/vault.yml)
Homelab / pbs-root-password         ← PBS web UI root@pam
Homelab / AdGuard admin password    ← plaintext password (before hashing)
Homelab / gallium-mtls-client-ca    ← client CA key passphrase
```

---

## Architecture decision: Multica cloud vs self-host

**Decision (2026-05-18): Multica cloud.**

### Options considered

| | Self-host | Cloud |
|---|---|---|
| Kanban data | On neon LXC (postgres in Docker) | multica.ai |
| UI access | SSH tunnel or reverse proxy required | Direct (any browser, any network) |
| Agent execution | Local on neon | Local on neon (same daemon) |
| Auth flow | Email → 6-digit code → JWT (manual DB injection on first setup) | multica.ai account |
| Ops overhead | Docker, JWT secret, postgres backup, manual setup | API token only |
| Data sovereignty | Full | Kanban content on multica.ai servers |

### Why self-host was tried first

The initial implementation followed the self-host quickstart to avoid any external dependency. However, the setup revealed friction that wasn't worth the trade-off for this use case:

- The Multica UI is bound to `127.0.0.1:3000` by Docker Compose (intentional, not configurable without patching). This forces a permanent SSH tunnel or a reverse proxy just to access the kanban.
- The first-login flow (email → 6-digit code) requires SMTP to be functional from the first run, with no fallback. Any SMTP misconfiguration (wrong credentials, alias vs real account) blocks the entire setup.
- `multica.cli` auth status and JWT management require a working local backend before Phase 2 can run at all.

### Why cloud was chosen

The deciding factor: **neon-agents is a public repository**. The kanban content (tickets, agent comments, skill definitions) contains no information that requires on-premise storage. Data sovereignty is not a concern here.

Cloud eliminates:
- The Docker stack (5 packages, APT repo, 6 Ansible tasks, docker-compose healthcheck)
- The postgres backup cron (nightly pg_dump to `/home/neonuser/.neon/backups/postgres`)
- `vault_multica_jwt_secret` (JWT secret for the self-hosted backend)
- The SSH tunnel requirement for UI access
- The manual first-login workaround via direct Postgres query

What stays identical in both modes:
- `multica daemon start` runs as a systemd service under `neonuser`
- Agent execution is always local — the daemon connects outbound to multica.ai; no inbound port opened
- SMTP is still needed for `context-nightly.sh` failure emails (unrelated to Multica)

### If switching back to self-host

Reverse the changes in `feat/multica-cloud` (PR #4). You will also need to:
1. Restore `vault_multica_jwt_secret` in vault
2. Re-add the Docker stack tasks to phase1
3. Re-add the postgres backup tasks
4. Run `multica setup self-host --server-url http://localhost:8080 --app-url http://localhost:3000` before phase2
5. Set up a reverse proxy or accept SSH tunnel for UI access
