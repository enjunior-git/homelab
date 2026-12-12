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

module "cloudflare" {
  source = "./modules/cloudflare"

  zone_id             = var.cloudflare_zone_id
  stats_tunnel_target = var.stats_tunnel_target
}
