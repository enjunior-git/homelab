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
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.0"
    }
  }
}

provider "proxmox" {
}

provider "cloudflare" {}

# module "kubernetes" {
#   source             = "./modules/kubernetes"
#   discover_guest_ips = var.discover_guest_ips
# }
#

module "rancher" {
  source = "./modules/rancher"

  proxmox_node         = "pve"
  proxmox_node_address = "192.168.15.100"
  gateway              = "192.168.15.1"

  cluster_name         = "staging"
  node_user            = "junior"
  kubernetes_version   = "v1.35.10+rke2r1"

  nodes = {
    # "staging-m01" = { vm_id = 10001, address = "192.168.15.151", roles = ["etcd", "controlplane", "worker"] }
    # "staging-m02" = { vm_id = 10002, address = "192.168.15.152", roles = ["etcd", "controlplane", "worker"] }
    # "staging-m03" = { vm_id = 10003, address = "192.168.15.153", roles = ["etcd", "controlplane", "worker"] }
  }
}

module "cloudflare" {
  source = "./modules/cloudflare"

  zone_id             = var.cloudflare_zone_id
  stats_tunnel_target = var.stats_tunnel_target
}
