module "rancher" {
  source = "./modules/rancher"
}

module "cloudflare" {
  source = "./modules/cloudflare"

  cloudflare_account_id = var.cloudflare_account_id
  zone_id               = var.cloudflare_zone_id
  stats_tunnel_target   = var.stats_tunnel_target
}

module "nfs" {
  source = "./modules/nfs"
}
