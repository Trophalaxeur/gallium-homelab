# Review brief

What a reviewer of this repository has to know. A review starts when a pull request is opened or marked ready, or with
`@claude review` (`.github/workflows/claude-review.yml`), which reads this file from `main`.

## What is here

The homelab of one person: Terraform and Ansible for one Proxmox host, its containers and one VM. `CLAUDE.md` holds the rules of
the project, `docs/` one guide per service. The repository is public. A play runs by hand from one workstation, on hosts that
are in use.

## What is serious here

| Severity | Examples |
|---|---|
| Blocking | A secret in clear in the repository, in a log or in the output of a task. A change that deletes data, makes Terraform replace a host, or locks SSH out. Something of the LAN opened to the Internet |
| Important | A play that stops halfway and leaves a host between two states. A service down, or restarted at every run. A backup or an alert that stops without a word. A wrong variable, group or template on a path that really runs. A step of a guide that fails when followed |
| Minor | A real defect with a small effect somebody would notice |

## What not to report

- What `ansible-lint` or `terraform fmt` says, names, wording, comments, refactoring.
- A risk without a path that leads to it here: one administrator, no other user on the hosts.
- The same pattern elsewhere in the repository, unless this change makes it more dangerous. Then say what is new.
- These choices:
  - What the PBS backups hold and how they are protected (2026-12-21).
  - The applications of Neon live under `flefevre.fr` until they get a domain of their own (`docs/neon.md`, "Test environment").
  - `playbook.yml` takes the host keys from `ssh-keyscan`; only the neon VM has a recorded one.
  - `vault_neon_private_words` may be empty: the playbook warns, and the maintainer fills it in.
  - LXC 101 and its Multica role stay as they are until they are retired.

## How to prove a finding here

There is no host, no vault key and no Terraform state here: never run a playbook, a plan or an apply.

- Follow the play in its order: which task, under which condition, in which state it leaves the host when the next one fails, and
  what a second run does. Give the `file:line` of each step.
- Run the shell of a task on made-up files in the checkout: exit codes, `pipefail`, a missing file, an empty list.
- The version of a module or of a tool matters: read its documentation or its source, never suppose.
- The code of Neon itself is in the public repository `Trophalaxeur/neon-agents`, at the commit `neon_runner_commit` names. Clone it
  when a finding depends on it.
