#!/usr/bin/env bash
set -euo pipefail

# Publish a Vagrant box to HCP Vagrant Registry
# Usage: HCP_CLIENT_ID=xxx HCP_CLIENT_SECRET=xxx ./scripts/publish.sh <box-file> [version]

BOX_FILE="${1:?Usage: $0 <box-file> [version]}"
VERSION="${2:-1.0.0}"
REGISTRY="theorigamicorporation"
BOX_NAME="talos-virtualbox"
PROVIDER="virtualbox"
ARCH="amd64"

if [[ -z "${HCP_CLIENT_ID:-}" || -z "${HCP_CLIENT_SECRET:-}" ]]; then
  echo "Error: HCP_CLIENT_ID and HCP_CLIENT_SECRET must be set"
  exit 1
fi

get_token() {
  curl -sf --request POST \
    --url https://auth.idp.hashicorp.com/oauth2/token \
    --header 'Content-Type: application/x-www-form-urlencoded' \
    --data grant_type=client_credentials \
    --data "client_id=${HCP_CLIENT_ID}" \
    --data "client_secret=${HCP_CLIENT_SECRET}" \
    --data audience=https://api.hashicorp.cloud | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])"
}

api() {
  local method="$1" endpoint="$2"
  shift 2
  local token
  token=$(get_token)
  curl -sf -X "$method" \
    -H "Authorization: Bearer $token" \
    -H "Content-Type: application/json" \
    "https://app.vagrantup.com/api/v2${endpoint}" \
    "$@"
}

echo "==> Creating box ${REGISTRY}/${BOX_NAME}..."
api POST "/boxes" \
  -d "{\"box\":{\"username\":\"${REGISTRY}\",\"name\":\"${BOX_NAME}\",\"short_description\":\"Talos Linux single-node Kubernetes cluster for VirtualBox.\",\"is_private\":false}}" \
  2>/dev/null || echo "    (box may already exist, continuing)"

echo "==> Creating version ${VERSION}..."
api POST "/box/${REGISTRY}/${BOX_NAME}/versions" \
  -d "{\"version\":{\"version\":\"${VERSION}\",\"description\":\"Talos Linux ${VERSION} — single-node Kubernetes cluster for VirtualBox.\"}}" \
  2>/dev/null || echo "    (version may already exist, continuing)"

echo "==> Creating provider ${PROVIDER}/${ARCH}..."
api POST "/box/${REGISTRY}/${BOX_NAME}/version/${VERSION}/providers" \
  -d "{\"provider\":{\"name\":\"${PROVIDER}\",\"architecture\":\"${ARCH}\"}}" \
  2>/dev/null || echo "    (provider may already exist, continuing)"

echo "==> Getting upload URL..."
UPLOAD_RESPONSE=$(api GET "/box/${REGISTRY}/${BOX_NAME}/version/${VERSION}/provider/${PROVIDER}/${ARCH}/upload")
UPLOAD_PATH=$(echo "$UPLOAD_RESPONSE" | python3 -c "import sys,json; print(json.load(sys.stdin)['upload_path'])")

echo "==> Uploading ${BOX_FILE} ($(du -h "$BOX_FILE" | cut -f1))..."
curl -f --progress-bar \
  -X PUT \
  -H "Content-Type: application/octet-stream" \
  --upload-file "$BOX_FILE" \
  "$UPLOAD_PATH"

echo ""
echo "==> Releasing version ${VERSION}..."
api PUT "/box/${REGISTRY}/${BOX_NAME}/version/${VERSION}/release" 2>/dev/null || true

echo "==> Done! Box published at: https://app.vagrantup.com/${REGISTRY}/boxes/${BOX_NAME}"
