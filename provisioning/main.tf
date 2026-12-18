module "rancher" {
  source = "./modules/rancher"
}

module "cloudflare" {
  source = "./modules/cloudflare"

  zone_id             = var.cloudflare_zone_id
  stats_tunnel_target = var.stats_tunnel_target
}
