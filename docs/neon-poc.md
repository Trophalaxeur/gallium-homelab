---
title: "Neon minimal pilot"
description: "Provision the dedicated Debian VM and prepare a private GitHub pilot with native Codex and Claude Code sessions."
---

# Neon minimal pilot

The `neon-poc` VM hosts a single issue worker, with a separate controller account for GitHub. Its allocation and inventory are opt-in. The legacy `neon` LXC has its own lifecycle. See the [design and acceptance tests](https://github.com/Trophalaxeur/neon-agents/tree/docs/neon-minimal-spec/docs/neon-minimal).

## Provision the VM

1. Reserve a Proxmox VM ID and private address. Select a prepared Debian 13 x86-64 cloud-init **VM** template with a single `scsi0` root disk of at most 30 GiB, QEMU guest agent running, and a `debian` account with sudo and key-based SSH. Verify the Terraform token can clone the template and allocate storage and networking. The VM budget is 2 vCPU, 4 GiB RAM and 30 GiB disk.
2. Connect the guest to an isolated bridge or VLAN. Outside the VM, require an egress policy that denies access to sensitive homelab services and hypervisor management, including via IPv6. Allow administrative SSH from the operator, DNS to the chosen resolver, and Internet destinations needed by apt, Node.js, GitHub and the provider sign-ins. Keep the GitHub App webhook disabled.
3. On the admin machine, write a private variable file. This illustrative allocation uses documentation addresses. Substitute the reserved resources and the isolated network values.

```hcl
neon_poc = {
  vmid          = 900
  template_vmid = 901
  datastore     = "vm-storage"
  bridge        = "vmbr2"
  vlan_id       = 50
  ipv4_cidr     = "192.0.2.10/24"
  gateway       = "192.0.2.1"
  dns_servers   = ["192.0.2.53"]
}
```

4. Run `./scripts/tf.sh plan -var-file=/absolute/private/neon-poc.tfvars` from the repository. Review that the planned VM is the sole resource addition and that legacy resources have no pending change in this plan. Apply only the reviewed plan. Confirm the guest starts, verify its SSH host key through the console, and check its network policy from the VM before creating any credentials there.
5. Provide an operator-local inventory source alongside the tracked inventory. Use the VM IP for the first deployment.

```ini
[neon_poc]
neon-poc.lan ansible_host=192.0.2.10 ansible_user=debian
```

Add the pilot to the `homelab` inventory group in the same private inventory if you want shared maintenance plays to include it. Add DNS rewrites for the administrative name and homelab domain through the existing AdGuard process with the verified pilot address. Use the IP until those rewrites resolve.

## Prepare the runner and App

On the admin machine, build from the reviewed Neon runner revision. The archives contain code and dependencies only. Keep the Linux x86-64 image archive and the runner archive on the admin machine for Ansible to transfer.

```bash
cd runner
npm ci
npm run build
npm prune --omit=dev
tar -cf /absolute/private/neon-runner.tar dist node_modules package.json package-lock.json

podman build --target worker -t localhost/neon-poc-worker -f Containerfile.worker .
podman save --format oci-archive -o /absolute/private/neon-worker.tar localhost/neon-poc-worker
podman image inspect --format '{{.Id}}' localhost/neon-poc-worker
sha256sum /absolute/private/neon-runner.tar /absolute/private/neon-worker.tar
```

The role pins the default Node binary against the [official release manifest](https://nodejs.org/dist/v24.24.0/SHASUMS256.txt). If you override the version, set its matching Node SHA-256 too. Installation compares archive digests and requires the expected Podman image ID before any agent can run.

Install a private GitHub App on the pilot repository only. Grant read/write for Issues, Pull requests and Contents. Record its app ID and installation ID. After merging the pilot configuration in the project repository, record the approved policy revision from its default branch and the numeric IDs of the two test issues and authorized actors. Place the PEM under `vault_neon_poc_github_app_pem` in the operator's encrypted apps variables.

The private extra-vars inventory file uses the keys below. Replace every placeholder before deploying. Omit the two activation flags until the preflight succeeds.

```yaml
neon_poc_deploy: true
neon_poc_start: false
neon_poc_publish: false
neon_poc_runner_archive: "/absolute/private/neon-runner.tar"
neon_poc_runner_sha256: "<runner archive SHA-256>"
neon_poc_worker_archive: "/absolute/private/neon-worker.tar"
neon_poc_worker_sha256: "<worker archive SHA-256>"
neon_poc_worker_image: "sha256:<worker image ID>"
neon_poc_app_id: 0
neon_poc_installation_id: 0
neon_poc_project_owner: "<owner>"
neon_poc_project_name: "<project>"
neon_poc_project_id: 0
neon_poc_base_ref: main
neon_poc_policy_sha: "<approved 40-character commit SHA>"
neon_poc_issue_numbers: []
neon_poc_actor_ids: []
```

From `ansible/`, run the syntax check and then the limited deployment. The existing `apps` vault identity is required on the admin machine.

```bash
ansible-playbook neon-poc.yml -i /absolute/private/neon-poc.ini --syntax-check
ansible-playbook neon-poc.yml -i /absolute/private/neon-poc.ini --limit neon_poc \
  -e @/absolute/private/neon-poc.yml -e @/absolute/private/neon-poc.vault.yml --check
ansible-playbook neon-poc.yml -i /absolute/private/neon-poc.ini --limit neon_poc \
  -e @/absolute/private/neon-poc.yml -e @/absolute/private/neon-poc.vault.yml
```

The check run previews package and identity changes. The apply verifies the packaged SQLite runtime, the worker's subordinate ID allocations and the rootless image import. A fresh install leaves the controller and socket stopped.

For the reproducible quota test, build and archive the optional quota fixture as a second image. Its local stand-in for the Codex App Server leaves partial changes in the checkout, then emits the terminal quota event. Claude still uses the normal worker image and its real native session.

```bash
podman build --target quota-fixture -f Containerfile.worker -t localhost/neon-quota-fixture .
podman save --format oci-archive -o /absolute/private/neon-quota-fixture.tar localhost/neon-quota-fixture
podman image inspect --format '{{.Id}}' localhost/neon-quota-fixture
sha256sum /absolute/private/neon-quota-fixture.tar
```

Set `neon_poc_quota_fixture_archive`, `neon_poc_quota_fixture_sha256` and `neon_poc_quota_fixture_image` to those values. Set `neon_poc_quota_fixture_issue` to the allowlisted issue reserved for this scenario. Use a fresh issue for each separate published run. To return to normal provider use, set the fixture issue to `0` and reload the two services at a safe checkpoint.

## Authenticate and start

On the VM, enable the two native sessions in the exact rootless store used by the worker. Use the image ID printed by `podman image inspect`. Confirm the two subscriptions and their usage-credit settings before enrollment.

```bash
worker_uid=$(id -u neon-worker)
worker_gid=$(id -g neon-worker)
image='sha256:<worker image ID>'
worker_podman() {
  sudo -u neon-worker env HOME=/var/lib/neon-poc/worker \
    XDG_RUNTIME_DIR="/run/user/$worker_uid" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$worker_uid/bus" podman "$@"
}
worker_podman run --rm -it --pull=never --userns=keep-id --user "$worker_uid:$worker_gid" -e HOME=/tmp -e CODEX_HOME=/auth \
  -v /var/lib/neon-poc/codex:/auth --entrypoint /usr/local/bin/codex "$image" login --device-auth
worker_podman run --rm -it --pull=never --userns=keep-id --user "$worker_uid:$worker_gid" -e HOME=/tmp -e CLAUDE_CONFIG_DIR=/auth \
  -v /var/lib/neon-poc/claude:/auth --entrypoint /usr/local/bin/claude "$image" auth login
```

- Verify both sessions with the CLI status commands in the same container mounts. Verify `worker_podman info` reports rootless mode and cgroup v2. Repeat a provider invocation with the worker's actual sandbox during acceptance.
- Check `sudo -u neon-worker test ! -r /etc/neon-poc/app.pem` and ensure neither the controller credentials nor the published clone are mounted into containers. Make a separate read/write sentinel available in a fixture checkout for the acceptance test.
- Set `neon_poc_start: true`, keep `neon_poc_publish: false`, and apply the limited deployment. Confirm the process only observes allowed issues. For the two acceptance issues, set `neon_poc_publish: true` and restart the controller after applying the configuration.
- Follow `journalctl -u neon-poc.service -u neon-worker.service` and the [acceptance suite](https://github.com/Trophalaxeur/neon-agents/blob/docs/neon-minimal-spec/docs/neon-minimal/06-recette-exploitation.md). The Unix socket belongs to the controller account and the worker inherits its listening file descriptor from systemd. Post commands only after the enabled controller has initialized the project's admission window.

For an upgrade, pause admission and wait for an execution checkpoint, then stop the controller before stopping the socket and worker. Verify the rootless store has no live Neon containers, then deploy the updated pinned release. Preserve the SQLite state, worktrees and native sessions on their respective private paths. For a rollback, first freeze admission and reconcile any already-created GitHub branch or PR before restoring a compatible release or snapshot.
