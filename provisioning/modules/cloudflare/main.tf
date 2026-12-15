terraform {
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.0"
    }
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
