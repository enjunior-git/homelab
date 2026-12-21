#!/usr/bin/env bash

set -euo pipefail

: "${PM_HOST:?Set PM_HOST}" ":${PM_SSH_USER:?Set PM_SSH_USER}" \
  ":${PM_NODE:?Set PM_NODE}" ":${VM_ID:?Set VM_ID}" \
  ":${DATASTORE:?Set DATASTORE}" ":${IMAGE_URL:?Set IMAGE_URL}" \
  ":${TEMPLATE_NAME:?Set TEMPLATE_NAME}" ":${IMAGE_NAME:?Set IMAGE_NAME}" \
  ":${REMOTE_DIR:?Set REMOTE_DIR}" ":${RANCHER_CA:?Set RANCHER_CA}"

if [[ ! -f "$RANCHER_CA" ]]; then
  echo "CA certificate not found: $RANCHER_CA" >&2
  exit 1
fi

ssh_target="${PM_SSH_USER}@${PM_HOST}"
remote_image="${REMOTE_DIR}/${IMAGE_NAME}"

echo "Uploading CA certificate to ${ssh_target}..."
scp "$RANCHER_CA" "${ssh_target}:/tmp/rancher.crt"

echo "Building Proxmox template ${VM_ID} (${TEMPLATE_NAME})..."
scp "${BASH_SOURCE[0]%/*}/setup.sh" "${ssh_target}:/tmp/setup.sh"
ssh "$ssh_target" bash /tmp/setup.sh \
  "$VM_ID" "$PM_NODE" "$DATASTORE" "$IMAGE_URL" "${IMAGE_CHECKSUM:--}" \
  "$TEMPLATE_NAME" "$remote_image" "$REMOTE_DIR"

echo "Template ${VM_ID} created successfully."
