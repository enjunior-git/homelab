terraform {
  required_version = ">= 1.10"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.116.1"
    }
    rancher2 = {
      source  = "rancher/rancher2"
      version = "15.1.2"
    }
    local = {
      source  = "hashicorp/local"
      version = "2.9.1"
    }
  }
}
