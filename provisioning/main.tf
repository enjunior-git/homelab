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

provider "proxmox" {
}

variable "discover_guest_ips" {
  description = "Read guest-agent IPv4 addresses after VM creation"
  type        = bool
  default     = true
}

module "kubernetes" {
  source             = "./modules/kubernetes"
  discover_guest_ips = var.discover_guest_ips
}