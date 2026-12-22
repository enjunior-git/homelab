locals {
  template_name = "debian-13-k8s-template"
  image_name    = "${local.template_name}.qcow2"
  remote_dir    = "/var/lib/vz/template/iso"
}

source "null" "debian_template" {
  communicator = "none"
}

build {
  name    = "proxmox-debian-template"
  sources = ["source.null.debian_template"]

  provisioner "shell-local" {
    environment_vars = [
      "PM_HOST=${var.proxmox_host}",
      "PM_SSH_USER=${var.proxmox_ssh_user}",
      "PM_NODE=${var.proxmox_node}",
      "VM_ID=${var.vm_id}",
      "DATASTORE=${var.datastore}",
      "IMAGE_URL=${var.image_url}",
      "IMAGE_CHECKSUM=${var.image_checksum}",
      "RANCHER_CA=${var.rancher_ca}",
      "TEMPLATE_NAME=${local.template_name}",
      "IMAGE_NAME=${local.image_name}",
      "REMOTE_DIR=${local.remote_dir}",
    ]

    script = "${path.root}/build.sh"
  }
}
