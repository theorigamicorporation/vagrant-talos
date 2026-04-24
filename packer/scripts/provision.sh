#!/usr/bin/env bash
# Runs on the HOST (shell-local) during the Packer build.
# Drives the full Talos install, bootstrap, and shutdown sequence via talosctl.
set -euo pipefail

OUTPUT_DIR="${OUTPUT_DIR:-$(cd "$(dirname "$0")/../.."; pwd)/output}"
VM_NAME="${VM_NAME:-packer-talos}"
TALOS_VERSION="${TALOS_VERSION:-v1.12.7}"

mkdir -p "${OUTPUT_DIR}"

# ── 1. Wait for Talos maintenance API ────────────────────────────────────────
echo "==> Waiting for Talos maintenance API on 127.0.0.1:50000..."
until nc -z 127.0.0.1 50000 2>/dev/null; do
  sleep 3
done
echo "    Ready."

# ── 2. Generate machine config ───────────────────────────────────────────────
echo "==> Generating machine config for endpoint https://127.0.0.1:6443..."
talosctl gen config talos-vagrant https://127.0.0.1:6443 \
  --output-dir "${OUTPUT_DIR}" \
  --force \
  --config-patch '[{
    "op": "add",
    "path": "/machine/install",
    "value": {
      "disk": "/dev/sda",
      "image": "ghcr.io/siderolabs/installer:'"${TALOS_VERSION}"'",
      "wipe": false
    }
  }]'

# ── 3. Change boot order to disk before triggering the install ───────────────
# This ensures that after Talos installs and reboots, VirtualBox boots from
# the HDD instead of the ISO (which would restart maintenance mode).
echo "==> Setting VirtualBox boot order to disk first..."
VBoxManage modifyvm "${VM_NAME}" --boot1 disk --boot2 none --boot3 none

# ── 4. Apply machine config ──────────────────────────────────────────────────
echo "==> Applying machine config (triggers install + reboot)..."
talosctl apply-config \
  --insecure \
  --nodes 127.0.0.1 \
  --file "${OUTPUT_DIR}/controlplane.yaml"

# ── 5. Wait for Talos to install, reboot from disk, and authenticate ─────────
# The install + reboot takes a few minutes (pulls installer image from ghcr.io).
# We poll with the generated talosconfig (TLS auth) — this only succeeds once
# the node is running from the installed disk with the applied config.
echo "==> Waiting for Talos to install, reboot, and come up from disk..."
echo "    (This pulls ~120 MB from ghcr.io and may take several minutes.)"

ELAPSED=0
TIMEOUT=600
until talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
    --endpoints 127.0.0.1 \
    --nodes 127.0.0.1 \
    version 2>/dev/null; do
  if [ "${ELAPSED}" -ge "${TIMEOUT}" ]; then
    echo "ERROR: Talos did not come up within ${TIMEOUT}s" >&2
    exit 1
  fi
  sleep 5
  ELAPSED=$((ELAPSED + 5))
done
echo "    Talos is running from installed disk."

# ── 6. Bootstrap etcd ────────────────────────────────────────────────────────
echo "==> Bootstrapping etcd..."
talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
  --endpoints 127.0.0.1 \
  --nodes 127.0.0.1 \
  bootstrap

# ── 7. Wait for cluster health ───────────────────────────────────────────────
echo "==> Waiting for cluster to be healthy (up to 10 minutes)..."
talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
  --endpoints 127.0.0.1 \
  --nodes 127.0.0.1 \
  health \
  --wait-timeout 10m

# ── 8. Fetch kubeconfig ──────────────────────────────────────────────────────
echo "==> Fetching kubeconfig..."
talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
  --endpoints 127.0.0.1 \
  --nodes 127.0.0.1 \
  kubeconfig \
  --force \
  "${OUTPUT_DIR}/kubeconfig"

echo "    Kubeconfig written to ${OUTPUT_DIR}/kubeconfig"

# ── 9. Shutdown ──────────────────────────────────────────────────────────────
echo "==> Shutting down Talos node..."
talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
  --endpoints 127.0.0.1 \
  --nodes 127.0.0.1 \
  shutdown \
  --timeout 60s || true  # non-zero exit is expected once the node powers off

echo "==> Waiting for VM to power off..."
until ! nc -z 127.0.0.1 50000 2>/dev/null; do
  sleep 3
done
sleep 10  # Buffer for VirtualBox to register the power-off state
echo "==> VM has powered off — build complete."
echo ""
echo "    talosconfig : ${OUTPUT_DIR}/talosconfig"
echo "    kubeconfig  : ${OUTPUT_DIR}/kubeconfig"
