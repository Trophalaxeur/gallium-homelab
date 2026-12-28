---
title: "Neon runner VM"
description: "Provision the neon VM, its network zone and the Neon runner, in simulated or live GitHub mode."
---

# Neon runner VM

VM 109 `neon` (192.168.1.69, 2 vCPU, 4 GiB RAM, 30 GiB disk) runs the Neon controller, its rootless Podman worker and
the test environment where the applications of the projects are put online.
It replaces the `neon` LXC (101, Multica), which stays until its last phase and keeps the name `neon.lan` until then. The VM
answers to `neon.flefevre.fr` for the web pages and to `neon-vm.lan` for SSH.
The design lives in [neon-agents](https://github.com/Trophalaxeur/neon-agents) (`docs/neon/`, `runner/README.md`).

| Piece | Where |
|---|---|
| Cluster firewall, Debian cloud image | `terraform/platform/`, platform token, `scripts/tf-platform.sh` |
| VM, VM firewall (network zone) | `terraform/neon-vm.tf`, routine token, `scripts/tf.sh` |
| DNS rewrites, PBS job (VMID 109), unattended upgrades | `ansible/playbook.yml` |
| Runner, worker and browser images, test environment, msmtp, nftables | `ansible/neon-runner.yml`, role `neon-runner`, settings in `ansible/group_vars/neon_vm/vars.yml` |
| Dashboard over HTTPS: Caddy, mTLS, certificate | `ansible/neon-runner.yml`, role `neon-runner` (`tasks/dashboard.yml`) on the VM, role `neon-cert` on adguard |

Runner modes (`neon_runner_mode`):

| Mode | GitHub | Agent | Credentials on the VM |
|---|---|---|---|
| `sim` | simulated, in `neon_runner_sim_path` | scripted (image target `scripted`) | none |
| `hybrid` | simulated | real Codex / Claude sessions (target `worker`) | provider sessions |
| `live` | GitHub App on the real recette repository | real | provider sessions, App key |

## Platform token (once, as root on gallium)

Cluster-level changes need rights the routine Terraform token does not have. They go through a second token, used only
by `terraform/platform/`.

```bash
pveum user add terraform-platform@pve --comment "Terraform platform resources"
pveum role add TerraformPlatform -privs "Sys.Audit Sys.Modify"
pveum role add TerraformPlatformStorage -privs "Datastore.Audit Datastore.AllocateTemplate"
pveum acl modify / --user terraform-platform@pve --role TerraformPlatform
pveum acl modify /storage/local --user terraform-platform@pve --role TerraformPlatformStorage
pveum user token add terraform-platform@pve platform_token --privsep 0 --expire <epoch, one year>
pveum role modify TerraformProv -privs "VM.GuestAgent.Audit" -append 1
```

Store the full `terraform-platform@pve!platform_token=<secret>` string as `proxmox_platform_api_token` in the infra
vault (`ansible-vault edit --vault-id infra@scripts/vault-pass-client.sh secrets/infra.vault.yml`, from the repository
root). Done on 2026-12-20; the token expires on 2027-12-20.

## Provision

Each apply follows a reviewed plan.

1. Platform: `scripts/tf-platform.sh init`, then `plan` and `apply`. It enables the Proxmox firewall with every policy
   left at ACCEPT and downloads the pinned Debian 13 genericcloud image to `local:import`. Right after the apply,
   check `https://192.168.1.32:8006` and `ssh root@192.168.1.32` from thallium; the NUC console is the fallback.
2. VM: `scripts/tf.sh plan` must only add the VM and its firewall options, IPSets and rules. After the apply, compare
   the SSH host key printed on the VM console (Proxmox UI → 109 → Console) with the one `ssh debian@192.168.1.69`
   offers, then record its ed25519 key as `neon_vm_host_key` in `ansible/group_vars/all/vars.yml`: `neon-runner.yml`
   refuses any other one.
3. DNS, backups, updates, from `ansible/`:
   `ansible-playbook playbook.yml --limit adguard` (rewrites),
   `ansible-playbook playbook.yml --limit proxmox` (PBS job with 109),
   `ansible-playbook playbook.yml --limit neon_vm` (unattended upgrades).
4. Runner, from `ansible/`: `ansible-playbook neon-runner.yml --check`, then without `--check`. The first run installs
   the packages, builds the runner, the worker image and the browser image on the VM from `neon_runner_commit`, and
   leaves the services stopped (`neon_runner_start: false`). In `sim` and `hybrid`, it also creates the simulated
   repository from the runner's synthetic seed and pins `policySha` to its seed commit. The browser image (Chromium,
   about 860 MB in each of two stores) is rebuilt only when `Containerfile.browser` changes; the older ones leave with the
   releases that used them. The play for palladium must have run before: the VM reads its client certificate there.
5. Guest agent: the role installed `qemu-guest-agent`. Set `agent.enabled = true` in `terraform/neon-vm.tf`, plan and
   apply (the VM reboots).

## Network zone

The Proxmox firewall on the VM NIC drops inbound traffic except SSH and HTTPS from the LAN, and outbound traffic to the
LAN except DNS to AdGuard, the Kuma push port and the `neon-zone` IPSet (the VM itself for now). The Internet stays
reachable over IPv4; IPv6 is dropped, and disabled inside the VM. In the VM, nftables lets only `neon-control` reach the
Kuma push port, where the Kuma UI also listens.

Check from the VM, then from inside a worker container (`worker_podman run`, below), before any provider login:

| Target | Expected |
|---|---|
| `192.168.1.32:8006`, `192.168.1.66:8123`, `192.168.1.62:8007` | refused or timed out |
| `192.168.1.65:3001` | refused for `neon-worker` and its containers, reachable as `neon-control` |
| AdGuard DNS, `api.github.com`, `registry.npmjs.org`, `api.openai.com`, `smtp.gmail.com:587` | reachable |

```bash
curl -sS -m 5 -o /dev/null -w '%{http_code}\n' -k https://192.168.1.32:8006   # expect a timeout
sudo -u neon-control curl -sS -m 5 -o /dev/null -w '%{http_code}\n' http://192.168.1.65:3001/   # expect a status code
sudo -u neon-worker curl -sS -m 5 -o /dev/null http://192.168.1.65:3001/   # expect a failure
```

## Simulated mode

Set `neon_runner_start: true` in `ansible/group_vars/neon_vm/vars.yml` and rerun `neon-runner.yml`. Drive the
simulated GitHub as the maintainer (numeric ID 17 in `neon_runner_actor_ids`):

```bash
neon_sim() {
  sudo -u neon-control env HOME=/var/lib/neon/control \
    /opt/neon/node-v24.24.0/bin/node /opt/neon/runner/dist/src/cli.js sim "$@" --dir /var/lib/neon/sim-shelf-m3
}
neon_sim issue --title "Add reading statistics" --body "Count the books read per year, as docs/spec.md describes."
neon_sim comment --issue 1 --author 17 --body "/neon start"
neon_sim show
journalctl -u neon-controller.service -u neon-worker.service -f
```

The simulated repository lives in `neon_runner_sim_path`, created once from the runner seed `neon_runner_sim_seed`:
`recette` (POC contract v1, issues in `neon_runner_issue_numbers` give one documentation PR each) or `shelf` /
`pantry` (contract v2, for lot preparation). A new seed needs a new path; the old repository stays as it was.

On any open issue, `/neon start` prepares a lot (`lot-<issue>`, or its name in `neon_runner_steering_issues`): triage, planner,
plan gates, proportionality when needed, then the story issues labelled `neon:proposed` and a preview comment; the run
waits for approval (`waiting_approval`). `/neon execute <lot>@v<N>` then runs its stories one after the other, within
`neon_runner_write_paths`: one pull request each into `neon/integration`, merged by you for the first three
(calibration), then by Neon. `/neon change <text>` on a pull request sends the story back with your request. The other
commands (`answer`, `resume`, `calibration`, `promote`) are in `runner/README.md` of
neon-agents.

With `neon_runner_autonomy: autonomous`, `/neon start` is the only comment a request needs: Neon approves, answers, merges and
moves `main` by itself, and mails when a critical matter waits for you. The default is `supervised`.

In `sim`, a `neon-sim:` line selects the scripted behaviour (`runner/src/sim/script.ts`):
`question | red | outside | blocked | assume | leak` on a POC issue;
`question | fix | story | backlog | flood | bad-ref | cycle | overbuilt | planner-blocked` on a steering issue, and
`neon-sim: us2 <directive>` there for the dev role of one story. `neon_sim merge --pr <n>` merges a PR as the maintainer.

## Provider sessions (hybrid and live)

Set `neon_runner_mode: hybrid` and rerun the playbook: it builds the `worker` image target and writes
`/var/lib/neon/codex/config.toml` (`cli_auth_credentials_store = "file"`: the containers have no keyring). Then sign in
once, in the worker's rootless store, from an interactive session (`ssh -t debian@neon-vm.lan`). The subscription
settings were checked on 2026-12-20 (ChatGPT Pro 100, credits off).

```bash
cd /   # podman fails when the current directory is unreadable by neon-worker
worker_uid=$(id -u neon-worker)
worker_gid=$(id -g neon-worker)
image=$(sudo python3 -c 'import json; print(json.load(open("/etc/neon/worker.json"))["image"])')
worker_podman() {
  sudo -u neon-worker env HOME=/var/lib/neon/worker \
    XDG_RUNTIME_DIR="/run/user/$worker_uid" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$worker_uid/bus" podman "$@"
}
# Same network and mounts as the runner's Codex containers.
codex_run() {
  worker_podman run --rm -it --pull=never --userns=keep-id --user "$worker_uid:$worker_gid" -e HOME=/tmp \
    -e CODEX_HOME=/auth -v /var/lib/neon/codex:/auth "$@"
}
codex_run --network slirp4netns:allow_host_loopback=false --entrypoint /usr/local/bin/codex "$image" login --device-auth
```

Open the printed URL on any device, sign in to ChatGPT and enter the code. If the device-code login is refused, use the
browser callback through a tunnel: `ssh -L 1455:127.0.0.1:1455 debian@neon-vm.lan` from thallium, then on the VM
`codex_run --network host --entrypoint /usr/local/bin/codex "$image" login`, and open the printed URL in thallium's
browser. Check with `codex_run --network slirp4netns:allow_host_loopback=false --entrypoint /usr/local/bin/codex "$image" login status`
and `sudo ls -l /var/lib/neon/codex` (`auth.json` owned by `neon-worker`, mode 0600). Never print `auth.json`: it holds
the tokens. `codex logout` the same way, or the ChatGPT session list, revokes the session.

Claude is a later fallback provider; its login follows the same pattern with `CLAUDE_CONFIG_DIR=/auth` mounted from
`/var/lib/neon/claude`.

Then check `worker_podman info` (rootless, cgroup v2) and `sudo -u neon-worker test ! -r /etc/neon/app.pem`.

## Journal, alerts and dashboard

The controller journals every transition in its SQLite state (schema 5, migrated in place from an older one when it starts).
Operator commands run as `neon-control` and read `/etc/neon/config.json`:

```bash
neon() {
  sudo -u neon-control env HOME=/var/lib/neon/control \
    /opt/neon/node-v24.24.0/bin/node /opt/neon/runner/dist/src/cli.js "$@" --config /etc/neon/config.json
}
neon trace list --issue 1                       # runs, and refused commands that never became a run
neon trace show <run id> --out /tmp/run.html    # self-contained report; --format json for the export
neon admin status                               # pause flag and freeze marker
neon admin pause --reason "maintenance"         # no new run or effect; effects in flight are reconciled
neon admin resume --reason "done"               # also clears a freeze, after journaling the resume
```

- **Alerts.** Mails go from `neon_runner_mail_from` to `neon_admin_email` through `/etc/msmtprc`. Kuma is used once a
  push monitor exists: create the push monitor "neon" in Uptime Kuma (heartbeat interval a few minutes, longer than
  `neon_runner_poll_ms`), store its token as `vault_kuma_push_neon` in the apps vault, rerun `neon-runner.yml`. The
  controller pushes `up` after each healthy tick and `down` when it is frozen, paused by a circuit breaker or when the
  GitHub poll is stale; Kuma alerts when the pushes stop.
- **Freeze.** A failed state write leaves `/var/lib/neon/control/state.sqlite.frozen` (cause inside), pushes `down`
  and sends one mail. Nothing starts until the cause is fixed and `neon admin resume` is run.
- **Unit failures.** Five controller failures in ten minutes, or a worker failure, start `neon-failure@<unit>`, which
  pushes `down` and mails.
- **Daily check.** `neon-check.timer` alerts at 08:00 (Paris) when more than 80 % of the disk is used, or when the dashboard is more
  than an hour old: `journalctl -u neon-check.service` says which.
- **Usage mail.** `neon-usage.timer` mails every day at 07:00 (Paris) what the agents used the day before: tokens by request and by
  agent, what they would cost through the API (nothing is billed, the subscription is a flat price), share of the Codex quota split between
  Neon and the rest of the account, the last seven days. It replaces the mail of the old `neon` LXC, which only counted Multica.
- **Dashboard.** `neon-dashboard.timer` regenerates `/var/lib/neon/dashboard` every minute (index, one page per
  request that is over, one per run, hypothesis register, refusals). Caddy serves it read-only at `https://neon.flefevre.fr`,
  on the LAN and [through palladium](palladium.md) from outside, and requires a client certificate: the client CA and the device
  list are palladium's (`roles/palladium/files`, [palladium.md](palladium.md#add-a-device)), so a device that reaches
  Home Assistant from outside also reads the dashboard, and revoking it there then re-running `neon-runner.yml`
  revokes it here. The server certificate is issued on adguard (`neon-cert` role, acme.sh DNS-01) and pushed to the
  VM's `certdeploy` user, which may only restart Caddy; that is why `neon-runner.yml` also runs on adguard
  (`--limit neon_vm` skips it). Caddy reads the files through the `neon-dashboard` group, not `neon-control`.
- **Journal export.** The same unit writes the journal as JSON files to `/var/lib/neon/sources/neon-journal`: the sessions, what
  each agent received, from whom, and what it produced, redacted like the rest. It is the outside data `neon-journal`, which a
  request may ask for: the containers of that project read it, and only read it. Every user of the VM can read that directory.
  The text each agent received is kept in `/var/lib/neon/control/prompts`.

## Packages

A project whose contract says `"packages": "npm"` may use packages of the npm registry; those Neon creates can. The worker installs them in a
container of its own, with a network and no provider session, without install scripts, from versions at least a week old. The
agents, the checks and the application then find them read-only, still without a network. The worker keeps the last twelve sets in
`/var/lib/neon/worker`; each application online keeps its own beside its code. The LAN stays closed to these containers, like to all the others.

## Test environment

A project whose `.neon/config.json` has an `app` block (`start`, `port`, and `data` if it stores anything) gets its application
online at `https://<repository name>.neon.flefevre.fr` each time a request is done. Same client
certificates as the dashboard, at home and from outside, where palladium checks the device first. A new project needs no change here: one wildcard name in AdGuard and one in the public
DNS, one wildcard certificate on each of the two hosts, one Caddy site on each.

- **Who runs it.** `neon-apps.service`, under its own user `neon-apps`: the applications stay away from the provider
  sessions, which `neon-worker` holds. The controller hands it an archive of the exact commit through
  `/var/lib/neon/apps-spool` and a private socket, `/run/neon/apps.sock`.
- **What an application gets.** One container `neon-app-<name>`: its code read-only, no network, no secret, 512 MB of
  memory, one CPU, 128 processes, `data` to write in (1 GB), and read-only the outside data its contract names. It answers on `/run/neon-apps/<name>/app.sock`, which
  Caddy reads through the `neon-dashboard` group.
- **What its pages may do.** Caddy adds a policy that keeps them from loading anything outside their own address, or sending it there in
  the background: the browser has the Internet, even if the application has not. Two things stay possible. A page can lead the browser to
  another address, with data in that address. An application can set a cookie for all of `flefevre.fr`, which the browser then sends to
  the other services: only a domain of its own would prevent it. So keep private data out of an application nobody has read.
- **A new version** is first started on empty data and visited like a person would. It replaces the version online only
  when these visits pass, and a version that does not start on the real data gives way to the former one, with the data
  as they were.
- **Memory.** 512 MB per application, 1.5 GB for all of them with the visits (`MemoryMax` of `neon-apps.service`): beyond that the
  kernel stops one of them, never the controller.
- **Data** lives in `/var/lib/neon/apps/online/<name>/data`. Nothing removes it: to take an application down for good,
  do it by hand, after a look at what it holds. The PBS backup of the VM covers it.

```bash
cd /
apps_uid=$(id -u neon-apps)
apps_podman() { sudo -u neon-apps env HOME=/var/lib/neon/apps XDG_RUNTIME_DIR="/run/user/$apps_uid" podman "$@"; }
apps_podman ps                          # one neon-app-<name> per application online
apps_podman logs neon-app-<name>
sudo systemctl restart neon-apps.service   # starts every application again
```

"No application answers here." in the browser means that nothing is online under that name; the comment Neon left on
the request says why.

Podman applies the limits of a container only when the service leaves the top of its cgroup free
(`DelegateSubgroup=main` in `neon-worker.service` and `neon-apps.service`). Without it, it runs the container unlimited
and says nothing. To check, while a container runs (`podman exec` is refused outside the service):

```bash
sudo sh -c 'cat /sys/fs/cgroup/system.slice/neon-apps.service/*/memory.max'   # "max" for main, 536870912 for each other
```

## Live mode (real recette repository)

1. **GitHub App** (Settings → Developer settings → GitHub Apps → New): any free name, any homepage URL, webhook **off**
   (Neon polls, the VM is not exposed), installable on this account only. Repository permissions: Contents, Issues and
   Pull requests read and write, Metadata read; everything else stays at no access (the [front desk](#front-desk) adds one). Without the Workflows permission,
   GitHub itself refuses a push that touches `.github/workflows/`.
2. Install it on the recette repository **only**. The App ID is on the App page; the installation ID ends the URL of the
   installation (`/installations/<id>`).
3. Generate a private key and store the PEM in the apps vault as a block scalar, `vault_neon_github_app_pem: |`, then
   delete the downloaded file. A lost key is replaced by a new one from the App page.
4. In `ansible/group_vars/neon_vm/vars.yml`:

| Variable | Value |
|---|---|
| `neon_runner_mode` | `live` |
| `neon_runner_publish` | `false` first (reads only), `true` once healthy cycles are in the journal |
| `neon_runner_app_id`, `neon_runner_installation_id` | the two numbers above |
| `neon_runner_project_owner`, `_name`, `_id` | the repository; `gh api repos/<owner>/<name> --jq .id` gives the ID |
| `neon_runner_policy_sha` | approved commit that holds `.neon/config.json`; a new contract needs a new SHA here |
| `neon_runner_actor_ids` | numeric GitHub user IDs allowed to command Neon (`gh api user --jq .id`) |
| `neon_runner_issue_numbers` | `[]`: any issue of the repository can then steer a lot |
| `neon_runner_steering_issues` | optional lot names, `[{number, lot}]`; issue 12 steers `lot-12` without one |
| `neon_runner_front_desk` | optional, `{owner, name, id}`: the repository of the [front desk](#front-desk) |
| `neon_runner_research` | optional, `live` or `cached`: facts are [looked up on the web](#web-research) |

## Front desk

A private repository where each issue is one request, in plain words. Neon reads it, finds the project it is about or creates
one, works there, and closes the issue on a report. No command is needed: opening the issue is the request.

1. Create the repository, private, with nothing in it but a README.
2. Give the App the repository permission **"Repository creation"**, read and write (App settings → Permissions), then accept the
   change on its installation: GitHub asks by mail, or shows it on the installation page. Neon creates private repositories
   with it, under your account, and nothing else: "Administration" stays at no access. Without this permission, Neon still serves
   the projects it knows, and says on the issue what it needs to create one.
3. Add the repository to the installation of the App ("Only select repositories").
4. Set `neon_runner_front_desk`, with the ID from `gh api repos/<owner>/<name> --jq .id`, and rerun `neon-runner.yml`.

- **What Neon creates.** A private repository under the same owner, named after the request, with the specification it wrote
  from the request, the checks, the licence (CC BY-NC 4.0) and its contract, `.neon/config.json`. It is `autonomous` from the start.
  Neon keeps the list of these projects in its state, so nothing is to add here. Three per 24 hours at most
  (`projectsPer24h` in `neon_runner_front_desk`).
- **An existing project.** Those of this file, and those Neon created. Any other repository stays out of its reach until you open it.
- **What needs you.** Only a critical matter: safety, spending, private data, the law, something irreversible, or work outside the
  request. Neon asks on the issue and by mail. Close the issue Neon opened in the project to drop a request.
- **The report.** What was done, what was chosen without asking, what went wrong, who stepped in and what is left to check, in the
  language of the request: on the issue, by mail, and on the dashboard with the pictures and the facts of the journal.
- **What you did by hand** on the VM is not in the journal, unless you say it. A report counts it then:

```bash
neon admin note --reason "Freed the disk and restarted the worker" [--repo <name>] [--issue <n>]
```

## Web research

With `neon_runner_research: live`, Neon looks up on the web the facts a request depends on, such as a legal rate, before it plans the work:
five questions at most, one search per request. `cached` reads pages the provider keeps instead of the sites themselves: a little safer,
less fresh. Empty, the default, nobody searches.

- **What leaves the house.** The questions, sent to OpenAI and from there to search engines. The agent that searches sees nothing else, and
  the firewall of the VM does not change. Code refuses a question with an address, a telephone number, an e-mail, a credential, a `.lan` name or the
  owner of the repository.
- **Names it cannot guess** (family, street, town, employer) go in the apps vault, never in this repository, and Neon refuses any
  question that holds one, whatever its case and accents. Leave out everyday words, which would block harmless questions:

```yaml
vault_neon_private_words: [<first name>, <street>, <town>]
```

  Without the list, the search still works and the playbook prints a warning.

- **What comes back.** Facts with their page, shown on the issue, in the report and in the product. The searches of each run are in its journal:
  `neon trace show <run> --format json`, field `searches`.

## Backup and restore

`neon-backup.timer` copies the state every hour to `/var/lib/neon/control/backups` (one checked file each, 48 kept); a
failure alerts like any other unit. The role takes one more before it switches to a new release. The daily PBS backup of the VM holds these copies too, and the pictures of the reports
(`/var/lib/neon/control/pictures`) and the text the agents received (`prompts`), which the hourly copy leaves out. To go back to one:

```bash
sudo systemctl stop neon-controller.service
sudo -u neon-control sh -c 'cd /var/lib/neon/control && mkdir replaced && mv state.sqlite* replaced/ && cp -p backups/state-<date>.sqlite3 state.sqlite'
sudo systemctl start neon-controller.service
```

GitHub is then ahead of the state. Neon finds its issues, comments and pull requests again by their markers, adopts the
stories already merged and repeats nothing. If it stops on a pull request it does not know, merge or close it, then reply
`/neon resume`. Remove `replaced/` once the next story went through.

## Upgrade and rollback

Bump `neon_runner_commit` and rerun `neon-runner.yml`: the role builds `/opt/neon/releases/<commit>` and a worker
image tagged with the commit, then copies the state, switches `/opt/neon/runner` and `worker.json` and restarts the services.
It stops before it changes anything when an agent is at work, since the restart would cut its turn: try again later, or
accept the loss with `-e neon_runner_force=true`. Applications online are back within seconds of the restart. The role keeps
the release it replaces, with its image, and removes the older ones: a rollback is the previous commit in the vars file, with the
previous `neon_runner_policy_sha` when both changed together, since a release refuses a contract with a key it does not know. SQLite state, the simulated GitHub and the provider sessions are kept across both.
State migrations are one-way: once a release has moved the state to a newer schema (`PRAGMA user_version`), the
releases before it cannot run on it, and going back needs the copy the role took just before the switch
([Backup and restore](#backup-and-restore)). It leaves with the hourly ones after two days: keep it aside to have longer.

```bash
sudo -u neon-control sh -c 'cd /var/lib/neon/control && mkdir before-schema-<n> && cp -p backups/state-<date>.sqlite3 before-schema-<n>/'
```
