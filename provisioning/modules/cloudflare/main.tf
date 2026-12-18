locals {
  a_records = {
    ai        = var.kubernetes_cluster_ip
    bookmarks = var.kubernetes_cluster_ip
    files     = var.kubernetes_cluster_ip
    food      = var.kubernetes_cluster_ip
    grafana   = var.kubernetes_cluster_ip
    longhorn  = var.kubernetes_cluster_ip
    "api.media" = var.kubernetes_cluster_ip
    media     = var.kubernetes_cluster_ip
    music     = var.kubernetes_cluster_ip
    n8n       = var.kubernetes_cluster_ip
    proxmox   = var.kubernetes_cluster_ip
    rancher   = var.rancher_ip
    rss       = var.kubernetes_cluster_ip
    s3        = var.kubernetes_cluster_ip
    start     = var.kubernetes_cluster_ip
  }
  cname_records = {
    blog    = "enjunior.ca"
    stats   = var.stats_tunnel_target
    homelab = var.stats_tunnel_target
    www     = "enjunior.ca"
  }
  workers = {
    "www.enjunior.ca/*" = "blog"
    "blog.enjunior.ca/*" = "blog"
  }
}

resource "cloudflare_record" "a" {
  for_each = local.a_records

  zone_id = var.zone_id
  name    = each.key
  type    = "A"
  content = each.value
  ttl     = 1
  proxied = false
}

resource "cloudflare_record" "cname" {
  for_each = local.cname_records
  zone_id = var.zone_id
  name    = each.key
  content = each.value
  type    = "CNAME"
  ttl     = 1
  proxied = true
}

resource "cloudflare_workers_route" "workers" {
  for_each = local.workers
  zone_id     = var.zone_id
  pattern     = each.key
  script_name = each.value
}

# resource "cloudflare_workers_route" "main" {
#   zone_id     = var.zone_id
#   pattern     = "enjunior.ca"
#   script_name = "blog"
# }

# Email
resource "cloudflare_record" "dmarc" {
  zone_id = var.zone_id
  name    = "_dmarc"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s;\""
  ttl     = 1
  proxied = false
}

resource "cloudflare_record" "dkim" {
  zone_id = var.zone_id
  name    = "*._domainkey"
  type    = "TXT"
  content = "\"v=DKIM1; p=\""
  ttl     = 1
  proxied = false
}

resource "cloudflare_record" "spf" {
  zone_id = var.zone_id
  name    = "@"
  type    = "TXT"
  content = "\"v=spf1 -all\""
  ttl     = 1
  proxied = false
}

# Buckets
resource "cloudflare_r2_bucket" "homelab-staging-longhorn-backups" {
  account_id = var.cloudflare_account_id
  name       = "homelab-staging-longhorn-backups"
  location   = "ENAM"
}
