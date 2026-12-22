locals {
  proxmox_node         = "pve"
  proxmox_node_address = "192.168.15.100"
  gateway              = "192.168.15.1"
}

resource "proxmox_download_file" "debian_template" {
  content_type = "vztmpl"
  datastore_id = "local"
  node_name    = local.proxmox_node
  file_name    = "debian-13-standard_13.6-1_amd64.tar.zst"
  url          = "http://download.proxmox.com/images/system/debian-13-standard_13.6-1_amd64.tar.zst"
}

resource "proxmox_virtual_environment_container" "this" {
  description   = "Temporary NFS server" # Will be reworked when I get a proper NAS node
  node_name     = local.proxmox_node
  vm_id         = 70000
  unprivileged  = false
  started       = true
  start_on_boot = true

  # Enabling this manually for now
  # features {
  #   nesting = true
  # }

  operating_system {
    template_file_id = proxmox_download_file.debian_template.id
    type             = "debian"
  }

  initialization {
    hostname = "nfs"

    ip_config {
      ipv4 {
        address = "192.168.15.160/24"
        gateway = local.gateway
      }
    }

    dns {
      servers = ["1.1.1.1"]
    }

    user_account {
      keys = [for k in split("\n", trimspace(file("${path.module}/../../../config/authorized_keys"))) : k if k != ""]
    }
  }

  cpu {
    cores = 1
  }

  memory {
    dedicated = 512
  }

  disk {
    datastore_id = "local-lvm"
    size         = 20
  }

  mount_point {
    volume = "local-lvm"
    path   = "/srv/nfs"
    size   = "10G"
  }

  network_interface {
    name   = "eth0"
    bridge = "vmbr0"
  }
}
