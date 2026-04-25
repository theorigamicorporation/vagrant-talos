#!/usr/bin/env bash
# Creates a fresh VDI + OVF base image for Packer's virtualbox-ovf builder.
# Downloads the Talos raw disk image once (cached). Regenerates VDI and OVF
# on every run so the disk is clean — stale state from prior runs causes
# etcd bootstrap failures.
set -euo pipefail

TALOS_VERSION="${TALOS_VERSION:-v1.12.7}"
DISK_SIZE_MB="${DISK_SIZE_MB:-20480}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PACKER_DIR="${SCRIPT_DIR}/.."

RAW_FILE="${PACKER_DIR}/talos-base.raw"
VDI_FILE="${PACKER_DIR}/talos-base.vdi"
OVF_FILE="${PACKER_DIR}/talos-base.ovf"

# Download raw image only when missing (cache it across builds).
if [ ! -f "${RAW_FILE}" ]; then
  echo "==> Downloading Talos ${TALOS_VERSION} raw disk image (metal-amd64.raw.zst)..."
  curl -fL "https://github.com/siderolabs/talos/releases/download/${TALOS_VERSION}/metal-amd64.raw.zst" \
    | zstd -d > "${RAW_FILE}"
else
  echo "==> Using cached raw image: ${RAW_FILE}"
fi

# Remove stale OVF, VMDK, and VDI from any prior build so we start clean.
echo "==> Cleaning up stale disk artifacts..."
VBoxManage closemedium disk "${VDI_FILE}" 2>/dev/null || true
rm -f "${OVF_FILE}" "${PACKER_DIR}"/talos-prep-disk*.vmdk "${VDI_FILE}"

echo "==> Converting raw image to VDI..."
VBoxManage convertfromraw "${RAW_FILE}" "${VDI_FILE}" --format VDI

echo "==> Resizing disk to ${DISK_SIZE_MB} MiB..."
VBoxManage modifyhd "${VDI_FILE}" --resize "${DISK_SIZE_MB}"

echo "==> Creating temporary VM for OVF export..."
VBoxManage unregistervm talos-prep --delete 2>/dev/null || true
VBoxManage createvm --name talos-prep --ostype Linux_64 --register
VBoxManage storagectl talos-prep --name "SATA" --add sata --controller IntelAhci
VBoxManage storageattach talos-prep \
  --storagectl "SATA" --port 0 --device 0 \
  --type hdd --medium "${VDI_FILE}"
VBoxManage modifyvm talos-prep \
  --memory 4096 \
  --cpus 2 \
  --boot1 disk \
  --boot2 none \
  --boot3 none \
  --boot4 none \
  --audio-enabled off \
  --usb off

echo "==> Exporting as OVF..."
VBoxManage export talos-prep --output "${OVF_FILE}" --ovf20

echo "==> Cleaning up temporary VM and VDI..."
VBoxManage storageattach talos-prep \
  --storagectl "SATA" --port 0 --device 0 --medium none 2>/dev/null || true
VBoxManage unregistervm talos-prep --delete 2>/dev/null || true
VBoxManage closemedium disk "${VDI_FILE}" --delete 2>/dev/null || true

echo "==> Prep complete. OVF ready at ${OVF_FILE}"
