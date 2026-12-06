terraform {
  required_providers {
    proxmox = {
      source  = "Telmate/proxmox"
      version = "= 3.0.2-rc10"
    }
  }
}

provider "proxmox" {
}

module "kubernetes" {
  source = "./modules/kubernetes"
}