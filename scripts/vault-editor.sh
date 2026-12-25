#!/usr/bin/env bash
# Editor for `ansible-vault edit` (`editor` in ansible/ansible.cfg): a throwaway VS Code.
# Its profile lives in RAM ($XDG_RUNTIME_DIR) and is deleted on exit. No extension is loaded and
# AI features, local history and hot exit are off: the editor keeps no plaintext copy and sends nothing to a model.
# `ansible-vault` itself writes the plaintext to a temporary file of its own while the window is open.
# Save, then close the window: `ansible-vault` waits for that before it encrypts the file again.
set -euo pipefail

profile=$(mktemp -d "${XDG_RUNTIME_DIR:?}/vault-editor.XXXXXX")
trap 'rm -rf "$profile" || true' EXIT

mkdir -p "$profile/data/User" "$profile/extensions"
cat > "$profile/data/User/settings.json" <<'JSON'
{
  "chat.disableAIFeatures": true,
  "editor.detectIndentation": false,
  "editor.tabSize": 2,
  "extensions.ignoreRecommendations": true,
  "files.autoSave": "off",
  "files.hotExit": "off",
  "security.workspace.trust.enabled": false,
  "telemetry.telemetryLevel": "off",
  "update.mode": "none",
  "workbench.localHistory.enabled": false,
  "workbench.startupEditor": "none"
}
JSON

code --wait --new-window --user-data-dir "$profile/data" --extensions-dir "$profile/extensions" "$@"
