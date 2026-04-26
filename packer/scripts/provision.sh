#!/usr/bin/env bash
# Runs on the HOST (shell-local) during the Packer build.
# Talos is already installed on disk (from the raw image). We just wait for
# maintenance mode to confirm the node is healthy, then let Packer halt and
# package it. No config is applied — the box boots in maintenance mode so
# consumers can apply their own machine config via talosctl apply-config --insecure.
set -euo pipefail

# ── Wait for Talos maintenance API ───────────────────────────────────────────
echo "==> Waiting for Talos maintenance API on 127.0.0.1:50000..."
ELAPSED=0
until nc -z 127.0.0.1 50000 2>/dev/null; do
  if [ "${ELAPSED}" -ge 120 ]; then
    echo "ERROR: Talos maintenance API not reachable after 2 minutes" >&2
    exit 1
  fi
  sleep 3
  ELAPSED=$((ELAPSED + 3))
done
echo "==> Maintenance API ready. Packer will halt the VM."
