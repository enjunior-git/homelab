provider "proxmox" {
  ssh {
    agent    = true
    username = "root"
    node {
      name    = local.proxmox_node
      address = local.proxmox_node_address
    }
  }
}

provider "rancher2" {
  ca_certs = file("${path.module}/../../../config/rancher-ca.crt")
}
