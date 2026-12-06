terraform {
  required_providers {
    proxmox = {
      source  = "Telmate/proxmox"
      version = "= 3.0.2-rc10"
    }
    external = {
      source  = "hashicorp/external"
      version = "~> 2.3"
    }
  }
}

resource "proxmox_vm_qemu" "talos" {
  for_each = local.talos_nodes

  name        = each.key
  target_node = each.value.target_node

  memory                 = each.value.memory
  agent                  = 1
  define_connection_info = false

  cpu {
    cores = 2
  }

  scsihw = "virtio-scsi-single"
  boot   = "order=scsi0;ide2;net0"

  network {
    id       = 0
    model    = "virtio"
    bridge   = "vmbr0"
    firewall = true
  }

  disks {
    ide {
      ide2 {
        cdrom {
          iso = "local:iso/metal-amd64.iso"
        }
      }
    }

    scsi {
      scsi0 {
        disk {
          storage  = "local-lvm"
          size     = each.value.storage_size
          iothread = true
        }
      }
    }
  }
}

data "external" "guest_ipv4" {
  for_each = var.discover_guest_ips ? proxmox_vm_qemu.talos : {}

  program = ["python3", "${path.module}/discover-guest-ip.py"]
  query = {
    node = each.value.target_node
    vmid = split("/", each.value.id)[2]
  }

  depends_on = [proxmox_vm_qemu.talos]
}