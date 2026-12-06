terraform {
  required_providers {
    proxmox = {
      source  = "Telmate/proxmox"
      version = "~> 2.9.0"
    }
  }
}

resource "proxmox_vm_qemu" "talos" {
  for_each = local.talos_nodes

  name        = each.key
  target_node = each.value.target_node

  cores  = 2
  memory = each.memory
  agent  = 1

  scsihw = "virtio-scsi-single"
  boot   = "order=virtio0;ide2;net0"
  # boot     = "cdn"
  iso = "local:iso/metal-amd64.iso"

  network {
    model    = "virtio"
    bridge   = "vmbr0"
    firewall = true
  }

  disk {
    slot     = 0
    type     = "scsi"
    storage  = "local-lvm"
    size     = "40G"
    iothread = 1
  }
}