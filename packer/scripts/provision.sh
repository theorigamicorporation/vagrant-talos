#!/usr/bin/env bash
# Runs on the HOST (shell-local) during the Packer build.
# Talos is already installed on disk (from the raw image) — no installer pull.
# We just apply config, wait for the reboot, bootstrap k8s, and shut down.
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
  --install-disk /dev/sda \
  --install-image "ghcr.io/siderolabs/installer:${TALOS_VERSION}" \
  --with-docs=false \
  --with-examples=false \
  --additional-sans 127.0.0.1 \
  --config-patch '{"machine":{"certSANs":["127.0.0.1"]}}'

# ── 3. Apply machine config ───────────────────────────────────────────────────
# Talos writes the config to disk and reboots. No installer image pull happens
# because the OS is already installed (raw disk image, not ISO boot).
echo "==> Applying machine config (triggers reboot)..."
talosctl apply-config \
  --insecure \
  --nodes 127.0.0.1 \
  --file "${OUTPUT_DIR}/controlplane.yaml"

# ── 4. Wait for Talos to come up configured (TLS-authenticated) ──────────────
# On a raw disk image the reboot after apply-config is fast. Poll with TLS
# auth using `get machinestatus` (simpler than version, no cluster routing).
# Show full output on each attempt so errors are visible in the Packer log.
echo "==> Waiting for Talos to come up configured (up to 10 minutes)..."
ELAPSED=0
until talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
    --endpoints 127.0.0.1 --nodes 10.0.2.15 \
    get machinestatus 2>&1; do
  echo "  (not ready yet, ${ELAPSED}s elapsed — retrying in 10s)"
  if [ "${ELAPSED}" -ge 600 ]; then
    echo "ERROR: Talos did not come up configured within 10 minutes" >&2
    exit 1
  fi
  sleep 10
  ELAPSED=$((ELAPSED + 10))
done
echo "    Talos is up and configured."

# ── 6. Bootstrap etcd ────────────────────────────────────────────────────────
echo "==> Bootstrapping etcd..."
talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
  --endpoints 127.0.0.1 --nodes 10.0.2.15 \
  bootstrap

# ── 7. Wait for cluster health ───────────────────────────────────────────────
echo "==> Waiting for cluster to be healthy (up to 10 minutes)..."
talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
  --endpoints 127.0.0.1 --nodes 10.0.2.15 \
  health --wait-timeout 10m

# ── 8. Fetch kubeconfig ──────────────────────────────────────────────────────
echo "==> Fetching kubeconfig..."
talosctl --talosconfig "${OUTPUT_DIR}/talosconfig" \
  --endpoints 127.0.0.1 --nodes 10.0.2.15 \
  kubeconfig --force "${OUTPUT_DIR}/kubeconfig"

echo "    kubeconfig -> ${OUTPUT_DIR}/kubeconfig"

echo "    talosconfig : ${OUTPUT_DIR}/talosconfig"
echo "    kubeconfig  : ${OUTPUT_DIR}/kubeconfig"
echo "==> Provisioning complete. Packer will halt the VM."
