#!/usr/bin/env bash

set -euo pipefail

: "${8:?Expected: VM_ID NODE DATASTORE IMAGE_URL IMAGE_CHECKSUM TEMPLATE_NAME IMAGE_PATH REMOTE_DIR}"

vm_id="$1"
node="$2"
datastore="$3"
image_url="$4"
image_checksum="$5"
template_name="$6"
image_path="$7"
remote_dir="$8"
image_cache_path="${remote_dir}/$(basename "$image_url")"

apt-get update
apt-get install -y libguestfs-tools wget
mkdir -p "$remote_dir"

if qm status "$vm_id" >/dev/null 2>&1; then
  echo "VM ID $vm_id already exists; refusing to overwrite it." >&2
  exit 1
fi

if [[ -f "$image_cache_path" ]]; then
  echo "Reusing cached source image $image_cache_path"
else
  echo "Downloading source image to $image_cache_path"
  wget --https-only --continue --output-document "$image_cache_path" "$image_url"
fi

rm -f "$image_path"
cp --reflink=auto "$image_cache_path" "$image_path"

if [[ "$image_checksum" != "-" ]]; then
  echo "$image_checksum  $image_cache_path" | sha256sum --check --status
fi

# nfs-common, cryptsetup, dmsetup, dmcrypt and linux-modules-extra are needed for Longhorn. Multipathd needs to be disabled too.
virt-customize -a "$image_path" \
  --install qemu-guest-agent \
  --firstboot-command 'apt-get update && apt-get install -y nfs-common cryptsetup dmsetup linux-modules-extra-$(uname -r)' \
  --firstboot-command 'systemctl enable qemu-guest-agent' \
  --firstboot-command 'systemctl disable --now multipathd' \
  --firstboot-command 'systemctl mask multipathd' \
  --firstboot-command 'modprobe dm_crypt' \
  --firstboot-command 'echo dm_crypt > /etc/modules-load.d/dm_crypt.conf' \
  --copy-in /tmp/rancher.crt:/usr/local/share/ca-certificates/ \
  --run-command 'update-ca-certificates' \
  --run-command 'printf %s\\n '\''GRUB_CMDLINE_LINUX_DEFAULT="${GRUB_CMDLINE_LINUX_DEFAULT} net.ifnames=0 biosdevname=0"'\'' > /etc/default/grub.d/60-ifnames.cfg && update-grub' \
  --run-command 'apt-get clean' \
  --truncate /etc/machine-id \
  --delete /var/lib/dbus/machine-id

qm create "$vm_id" \
  --name "$template_name" \
  --machine q35 \
  --bios ovmf \
  --ostype l26 \
  --cpu host \
  --cores 2 \
  --memory 4096 \
  --scsihw virtio-scsi-single \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket \
  --vga serial0

qm set "$vm_id" --efidisk0 "${datastore}:0,efitype=4m,pre-enrolled-keys=0"
qm set "$vm_id" --scsi0 "${datastore}:0,import-from=${image_path},discard=on,ssd=1"
qm disk resize "$vm_id" scsi0 32G
qm set "$vm_id" --boot order=scsi0 --ide2 "${datastore}:cloudinit"
qm template "$vm_id"

rm -f "$image_path" /tmp/rancher.crt /tmp/setup.sh
