#!/usr/bin/env bash
# Runs a command with the Scaleway bucket-admin API key (a key of the bucket policy's
# OWNER_PRINCIPAL) from the infra vault in its environment only:
#   scripts/with-scaleway.sh scripts/scaleway-bucket-bootstrap.sh
#   scripts/with-scaleway.sh aws --endpoint-url https://s3.fr-par.scw.cloud s3 ls
set -euo pipefail

[[ $# -gt 0 ]] || { echo "usage: $0 <command> [args…]" >&2; exit 2; }

while IFS= read -r -d '' pair; do
  export "${pair?}"
done < <("$(dirname "$0")/infra-vault.sh" env scaleway_admin_env)

exec "$@"
