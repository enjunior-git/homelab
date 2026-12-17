module "rancher" {
  source = "./modules/rancher"

  proxmox_node         = "pve"
  proxmox_node_address = "192.168.15.100"
  gateway              = "192.168.15.1"

  cluster_name         = "staging"
  node_user            = "junior"
  kubernetes_version   = "v1.35.10+rke2r1" # update to 1.36.6 when there are two nodes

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

  a_records = {
    ai = var.kubernetes_cluster_ip
    bookmarks = var.kubernetes_cluster_ip
    files = var.kubernetes_cluster_ip
    food = var.kubernetes_cluster_ip
    grafana = var.kubernetes_cluster_ip
    longhorn = var.kubernetes_cluster_ip
    "api.media" = var.kubernetes_cluster_ip
    media = var.kubernetes_cluster_ip
    music = var.kubernetes_cluster_ip
    n8n = var.kubernetes_cluster_ip
    proxmox = var.kubernetes_cluster_ip
    rancher = var.rancher_ip
    rss = var.kubernetes_cluster_ip
    s3 = var.kubernetes_cluster_ip
    start = var.kubernetes_cluster_ip
  }
  cname_records = {
    blog = "enjunior.ca"
    stats = var.stats_tunnel_target
    homelab = var.stats_tunnel_target
    www = "enjunior.ca"
  }
  workers = {
    "www.enjunior.ca/*" = "blog"
    "blog.enjunior.ca/*" = "blog"
  }
}
