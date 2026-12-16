#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
command -v git >/dev/null 2>&1 || { echo "git is required" >&2; exit 1; }
git -C "$ROOT_DIR" diff --quiet || { echo "Local changes detected; backup or commit them first." >&2; exit 1; }
git -C "$ROOT_DIR" pull --ff-only origin main
if [[ -x /opt/bumiayuvpn/venv/bin/pip ]]; then
  /opt/bumiayuvpn/venv/bin/pip install -r "$ROOT_DIR/application/requirements.txt"
fi
echo "Source updated. Services were not restarted automatically."
