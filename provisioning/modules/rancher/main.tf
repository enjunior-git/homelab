locals {
  proxmox_node         = "pve"
  proxmox_node_address = "192.168.15.100"
  gateway              = "192.168.15.1"
  cluster_name         = "staging"
  node_user            = "junior"
  kubernetes_version   = "v1.35.10+rke2r1" # TODO: update to 1.36.6 when there are two nodes
  nodes = {
    "staging-m01" = {
      vm_id        = 10001,
      proxmox_node = "pve"
      address      = "192.168.15.151",
      roles        = ["etcd", "controlplane", "worker"],
      cores        = 4
      memory       = 4096
      disk_gb      = 64
    }
    # "staging-m02" = {
    #   vm_id = 10002,
    #   proxmox_node = "pve"
    #   address = "192.168.15.152",
    #   roles = ["etcd", "controlplane", "worker"],
    #   cores = 4
    #   memory = 4096
    #   disk_gb = 64
    # }
    # "staging-m03" = {
    #   vm_id = 10003,
    #   proxmox_node = "pve"
    #   address = "192.168.15.153",
    #   roles = ["etcd", "controlplane", "worker"],
    #   cores = 4
    #   memory = 4096
    #   disk_gb = 64
    # }
  }
}

resource "rancher2_cluster_v2" "this" {
  name               = local.cluster_name
  kubernetes_version = local.kubernetes_version

  rke_config {
    machine_global_config = yamlencode({
      cni = "canal",
      ingress-controller: "traefik"
    })

    upgrade_strategy {
      control_plane_concurrency = "1"
      worker_concurrency        = "1"

      control_plane_drain_options {
        enabled               = true
        delete_empty_dir_data = true
      }
      worker_drain_options {
        enabled               = true
        delete_empty_dir_data = true
      }
    }

    etcd {
      snapshot_schedule_cron = "0 */5 * * *"
      snapshot_retention     = 5
    }
  }
}

# Node registration
locals {
  registration_command = trimspace(
    rancher2_cluster_v2.this.cluster_registration_token[0].node_command
  )
}

resource "proxmox_virtual_environment_file" "register" {
  for_each = local.nodes

  content_type = "snippets"
  datastore_id = var.snippet_datastore_id
  node_name    = each.value.proxmox_node
  file_mode    = "0600"

  source_raw {
    file_name = "${each.key}.yaml"
    data = templatefile("${path.module}/register.yaml.tftpl", {
      command = local.registration_command
      roles   = join(" ", formatlist("--%s", each.value.roles))
    })
  }
}

resource "proxmox_virtual_environment_vm" "node" {
  for_each = local.nodes

  name            = each.key
  description     = "RKE2 node of cluster ${local.cluster_name}, managed by Terraform"
  tags            = ["terraform", "kubernetes", local.cluster_name]
  node_name       = each.value.proxmox_node
  vm_id           = each.value.vm_id
  on_boot         = true
  started         = true
  stop_on_destroy = true

  clone {
    vm_id = var.template_vm_id
    full  = true
  }

  machine       = "q35"
  bios          = "ovmf"
  scsi_hardware = "virtio-scsi-single"

  agent {
    enabled = true
  }

  operating_system {
    type = "l26"
  }

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  disk {
    interface    = "scsi0"
    datastore_id = var.datastore_id
    size         = each.value.disk_gb
    discard      = "on"
    ssd          = true
    file_format  = "raw"
  }

  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  serial_device {}

  vga {
    type = "serial0"
  }

  initialization {
    datastore_id = var.datastore_id
    interface    = "ide2"

    dns {
      servers = var.dns_servers
    }

    ip_config {
      ipv4 {
        address = "${each.value.address}/24"
        gateway = local.gateway
      }
    }

    user_account {
      username = local.node_user
      keys     = [for k in split("\n", trimspace(file("${path.module}/../../../config/${var.authorized_keys_file}"))) : k if k != ""]
    }

    vendor_data_file_id = proxmox_virtual_environment_file.register[each.key].id
  }
}

# Wait until rancher reports the cluster as Active
resource "rancher2_cluster_sync" "this" {
  cluster_id = rancher2_cluster_v2.this.cluster_v1_id

  depends_on = [proxmox_virtual_environment_vm.node]

  timeouts {
    create = "15m"
  }
}

# Write the kubeconfig into this repo so that it can be used
resource "local_sensitive_file" "kubeconfig" {
  content         = rancher2_cluster_sync.this.kube_config
  filename        = "${path.module}/../../../config/kubeconfig/${local.cluster_name}.yaml"
  file_permission = "0600"
}
