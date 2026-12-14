#!/usr/bin/env bash
# Reads secrets/infra.vault.yml (vault ID `infra`) for the wrapper scripts. Never prints to a
# terminal on purpose: its output is meant for a pipe or a command substitution.
#
#   infra-vault.sh get <key>   scalar value, no trailing newline
#   infra-vault.sh env <key>   mapping as NUL-separated KEY=VALUE pairs (for `export`)
set -euo pipefail

repo_dir=$(cd "$(dirname "$0")/.." && pwd)
vault_file="$repo_dir/secrets/infra.vault.yml"

mode=${1:-}
key=${2:?usage: $0 get|env <key>}

ansible-vault decrypt --output - --vault-id "infra@$repo_dir/scripts/vault-pass-client.sh" "$vault_file" |
  python3 -c '
import sys, yaml
mode, key = sys.argv[1], sys.argv[2]
value = (yaml.safe_load(sys.stdin) or {}).get(key)
if mode == "get" and isinstance(value, str):
    sys.stdout.write(value)
elif mode == "env" and isinstance(value, dict):
    sys.stdout.write("".join(f"{k}={v}\0" for k, v in value.items()))
else:
    sys.exit(f"infra-vault: {key} is not usable with {mode}")
' "$mode" "$key"
